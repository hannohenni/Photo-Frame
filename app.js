(() => {
  "use strict";

  const DB_NAME = "photo-frame-local";
  const DB_VERSION = 1;
  const STORE_NAME = "photos";
  const SETTINGS_KEY = "photo-frame-settings-v1";
  const MAX_SLIDESHOW_PHOTOS = 60;
  const WEATHER_REFRESH_MS = 30 * 60 * 1000;

  const $ = (id) => document.getElementById(id);
  const ui = {
    setup: $("setupScreen"),
    slideshow: $("slideshowScreen"),
    photoCount: $("photoCount"),
    summary: $("photoSummary"),
    title: $("collectionTitle"),
    description: $("collectionDescription"),
    thumbnails: $("thumbnailStrip"),
    addPhotos: $("addPhotosButton"),
    addFolder: $("addFolderButton"),
    clearPhotos: $("clearPhotosButton"),
    photoFiles: $("photoFiles"),
    folderFiles: $("folderFiles"),
    photoStatus: $("photoStatus"),
    start: $("startButton"),
    duration: $("durationSelect"),
    showDateTime: $("showDateTime"),
    showWeather: $("showWeather"),
    install: $("installButton"),
    offlineStatus: $("offlineStatus"),
    stage: $("stage"),
    singleView: $("singleView"),
    mosaicView: $("mosaicView"),
    photoA: $("photoA"),
    photoB: $("photoB"),
    overlays: $("frameControls"),
    exit: $("exitButton"),
    weatherOverlay: $("weatherOverlay"),
    weatherGlyph: $("weatherGlyph"),
    temperature: $("temperature"),
    weatherCondition: $("weatherCondition"),
    clockOverlay: $("clockOverlay"),
    clockTime: $("clockTime"),
    clockDate: $("clockDate"),
    toast: $("toast")
  };

  const defaultSettings = {
    displayMode: "single",
    duration: 60,
    showDateTime: true,
    showWeather: false
  };
  let settings = readSettings();
  let dbPromise;
  let storedPhotos = [];
  let slideshowPhotos = [];
  let photoUrls = [];
  let currentIndex = 0;
  let activeImage = ui.photoA;
  let slideshowTimer = null;
  let clockTimer = null;
  let weatherTimer = null;
  let wakeLock = null;
  let toastTimer = null;
  let tapTimer = null;
  let lastTapAt = 0;
  let controlsVisible = false;
  let deferredInstallPrompt = null;
  let isRunning = false;
  let cachedWeather = null;

  function readSettings() {
    try {
      const saved = JSON.parse(localStorage.getItem(SETTINGS_KEY) || "{}");
      return { ...defaultSettings, ...saved };
    } catch {
      return { ...defaultSettings };
    }
  }

  function saveSettings() {
    try {
      localStorage.setItem(SETTINGS_KEY, JSON.stringify(settings));
    } catch {
      showToast("Your browser could not save the settings.");
    }
  }

  function openDatabase() {
    if (dbPromise) return dbPromise;
    dbPromise = new Promise((resolve, reject) => {
      if (!("indexedDB" in window)) {
        reject(new Error("This browser does not support local photo storage."));
        return;
      }
      const request = indexedDB.open(DB_NAME, DB_VERSION);
      request.onupgradeneeded = () => {
        const database = request.result;
        if (!database.objectStoreNames.contains(STORE_NAME)) {
          const store = database.createObjectStore(STORE_NAME, { keyPath: "id" });
          store.createIndex("addedAt", "addedAt", { unique: false });
        }
      };
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error || new Error("Could not open photo storage."));
      request.onblocked = () => reject(new Error("Photo storage is busy in another tab. Close other Photo Frame tabs and retry."));
    });
    return dbPromise;
  }

  async function getAllPhotos() {
    const database = await openDatabase();
    return new Promise((resolve, reject) => {
      const transaction = database.transaction(STORE_NAME, "readonly");
      const request = transaction.objectStore(STORE_NAME).getAll();
      request.onsuccess = () => resolve(request.result || []);
      request.onerror = () => reject(request.error || new Error("Could not read your photos."));
    });
  }

  async function storePhotos(records) {
    if (!records.length) return;
    const database = await openDatabase();
    return new Promise((resolve, reject) => {
      const transaction = database.transaction(STORE_NAME, "readwrite");
      const store = transaction.objectStore(STORE_NAME);
      for (const record of records) store.put(record);
      transaction.oncomplete = () => resolve();
      transaction.onerror = () => reject(transaction.error || new Error("Could not save the selected photos."));
      transaction.onabort = () => reject(transaction.error || new Error("Saving photos was cancelled. Your browser may be out of storage."));
    });
  }

  async function deleteAllPhotos() {
    const database = await openDatabase();
    return new Promise((resolve, reject) => {
      const transaction = database.transaction(STORE_NAME, "readwrite");
      transaction.objectStore(STORE_NAME).clear();
      transaction.oncomplete = resolve;
      transaction.onerror = () => reject(transaction.error || new Error("Could not remove the photos."));
    });
  }

  function shuffle(items) {
    const copy = items.slice();
    for (let i = copy.length - 1; i > 0; i -= 1) {
      const j = Math.floor(Math.random() * (i + 1));
      [copy[i], copy[j]] = [copy[j], copy[i]];
    }
    return copy;
  }

  function formatPhotoCount(count) {
    return `${count.toLocaleString()} photo${count === 1 ? "" : "s"}`;
  }

  async function updatePhotoUI() {
    storedPhotos = await getAllPhotos();
    storedPhotos.sort((a, b) => (b.addedAt || 0) - (a.addedAt || 0));
    const count = storedPhotos.length;
    ui.photoCount.textContent = formatPhotoCount(count);
    ui.start.disabled = count === 0;
    ui.clearPhotos.hidden = count === 0;
    ui.thumbnails.replaceChildren();
    ui.thumbnails.hidden = count === 0;

    if (!count) {
      ui.title.textContent = "No photos added yet";
      ui.description.textContent = "Add individual images or import a whole folder.";
      ui.summary.classList.add("empty-summary");
      return;
    }

    ui.title.textContent = "Your photo collection is ready";
    ui.description.textContent = `${formatPhotoCount(count)} saved on this device`;
    ui.summary.classList.remove("empty-summary");

    for (const photo of storedPhotos.slice(0, 9)) {
      const image = document.createElement("img");
      image.alt = photo.name || "Imported photo";
      image.loading = "lazy";
      const url = URL.createObjectURL(photo.blob);
      image.src = url;
      image.addEventListener("load", () => URL.revokeObjectURL(url), { once: true });
      image.addEventListener("error", () => URL.revokeObjectURL(url), { once: true });
      ui.thumbnails.append(image);
    }

    try {
      const estimate = await navigator.storage?.estimate?.();
      if (estimate?.quota && estimate?.usage) {
        const used = Math.round((estimate.usage / estimate.quota) * 100);
        ui.photoStatus.textContent = `Saved locally in this browser · Approx. ${used}% of available browser storage used`;
      } else {
        ui.photoStatus.textContent = "Photos stay on this device. Nothing is uploaded to a server.";
      }
    } catch {
      ui.photoStatus.textContent = "Photos stay on this device. Nothing is uploaded to a server.";
    }
  }

  function getImageDimensions(file) {
    return new Promise((resolve) => {
      const url = URL.createObjectURL(file);
      const image = new Image();
      image.onload = () => {
        resolve({ width: image.naturalWidth || 1, height: image.naturalHeight || 1 });
        URL.revokeObjectURL(url);
      };
      image.onerror = () => {
        resolve({ width: 4, height: 3 });
        URL.revokeObjectURL(url);
      };
      image.src = url;
    });
  }

  async function requestPersistentStorage() {
    try {
      if (navigator.storage?.persist) await navigator.storage.persist();
    } catch {
      // A denial is not fatal; storage remains managed by the browser.
    }
  }

  async function importFiles(fileList) {
    const files = Array.from(fileList || []).filter((file) => file && (file.type.startsWith("image/") || /\.(jpe?g|png|gif|webp|bmp|heic|heif|avif|tiff?)$/i.test(file.name)));
    if (!files.length) {
      showToast("No supported image files were found.");
      return;
    }

    ui.photoStatus.textContent = `Preparing ${files.length.toLocaleString()} image${files.length === 1 ? "" : "s"}…`;
    ui.addPhotos.disabled = true;
    ui.addFolder.disabled = true;
    ui.start.disabled = true;

    try {
      await requestPersistentStorage();
      const existing = await getAllPhotos();
      const fingerprints = new Set(existing.map((photo) => `${photo.name}|${photo.size}|${photo.lastModified}`));
      const records = [];
      let duplicateCount = 0;

      for (let index = 0; index < files.length; index += 1) {
        const file = files[index];
        const fingerprint = `${file.name}|${file.size}|${file.lastModified}`;
        if (fingerprints.has(fingerprint)) {
          duplicateCount += 1;
          continue;
        }
        fingerprints.add(fingerprint);
        const dimensions = await getImageDimensions(file);
        records.push({
          id: (crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${index}-${Math.random().toString(16).slice(2)}`),
          name: file.name,
          size: file.size,
          lastModified: file.lastModified,
          width: dimensions.width,
          height: dimensions.height,
          blob: file,
          addedAt: Date.now() + index
        });
        if (records.length % 8 === 0 || index === files.length - 1) {
          ui.photoStatus.textContent = `Preparing photos… ${index + 1} of ${files.length}`;
        }
      }

      await storePhotos(records);
      await updatePhotoUI();
      const addedMessage = records.length ? `${formatPhotoCount(records.length)} added` : "No new photos to add";
      const duplicateMessage = duplicateCount ? ` · ${duplicateCount} duplicate${duplicateCount === 1 ? "" : "s"} skipped` : "";
      ui.photoStatus.textContent = `${addedMessage}${duplicateMessage}. Photos are stored locally on this device.`;
      showToast(records.length ? `${records.length} photo${records.length === 1 ? "" : "s"} added` : "Your collection is already up to date");
    } catch (error) {
      console.error(error);
      const message = error?.name === "QuotaExceededError"
        ? "Browser storage is full. Remove some photos or free up space, then try again."
        : (error?.message || "Could not save those photos.");
      ui.photoStatus.textContent = message;
      showToast(message);
      await updatePhotoUI().catch(() => {});
    } finally {
      ui.addPhotos.disabled = false;
      ui.addFolder.disabled = false;
      ui.photoFiles.value = "";
      ui.folderFiles.value = "";
    }
  }

  function showToast(message) {
    ui.toast.textContent = message;
    ui.toast.classList.add("is-visible");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => ui.toast.classList.remove("is-visible"), 2800);
  }

  function setDisplayMode(mode) {
    settings.displayMode = mode === "mosaic" ? "mosaic" : "single";
    document.querySelectorAll("[data-mode]").forEach((button) => {
      const selected = button.dataset.mode === settings.displayMode;
      button.classList.toggle("is-selected", selected);
      button.setAttribute("aria-pressed", String(selected));
    });
    saveSettings();
  }

  function syncSettingsToUI() {
    setDisplayMode(settings.displayMode);
    ui.duration.value = String(settings.duration);
    ui.showDateTime.checked = Boolean(settings.showDateTime);
    ui.showWeather.checked = Boolean(settings.showWeather);
  }

  function createPhotoURL(photo) {
    return URL.createObjectURL(photo.blob);
  }

  function releasePhotoURLs() {
    for (const url of photoUrls) URL.revokeObjectURL(url);
    photoUrls = [];
  }

  function startPhotoSequence() {
    releasePhotoURLs();
    const selected = shuffle(storedPhotos).slice(0, MAX_SLIDESHOW_PHOTOS);
    slideshowPhotos = selected.map((photo) => ({
      ...photo,
      url: createPhotoURL(photo),
      aspect: (photo.width || 4) / Math.max(photo.height || 3, 1)
    }));
    photoUrls = slideshowPhotos.map((photo) => photo.url);
    currentIndex = slideshowPhotos.length > 1 ? Math.floor(Math.random() * slideshowPhotos.length) : 0;
  }

  function setControlsVisible(visible) {
    controlsVisible = visible;
    ui.overlays.hidden = !visible;
  }

  async function requestWakeLock() {
    if (!isRunning || !navigator.wakeLock?.request || document.visibilityState !== "visible") return;
    try {
      if (wakeLock && !wakeLock.released) return;
      wakeLock = await navigator.wakeLock.request("screen");
      wakeLock.addEventListener("release", () => { wakeLock = null; });
    } catch {
      // The slideshow still runs when the platform does not allow a wake lock.
    }
  }

  async function releaseWakeLock() {
    try {
      if (wakeLock && !wakeLock.released) await wakeLock.release();
    } catch {
      // Nothing else to do.
    }
    wakeLock = null;
  }

  async function enterFullscreen() {
    try {
      if (!document.fullscreenElement && document.documentElement.requestFullscreen) {
        await document.documentElement.requestFullscreen({ navigationUI: "hide" });
      }
    } catch {
      // iOS Safari does not expose standard document fullscreen; standalone mode is still immersive.
    }
  }

  async function exitFullscreen() {
    try {
      if (document.fullscreenElement && document.exitFullscreen) await document.exitFullscreen();
    } catch {
      // Ignore unsupported fullscreen exit.
    }
  }

  function startSlideshow() {
    if (!storedPhotos.length) return;
    startPhotoSequence();
    isRunning = true;
    ui.setup.hidden = true;
    ui.slideshow.hidden = false;
    document.body.classList.add("is-slideshow");
    setControlsVisible(false);
    ui.weatherOverlay.hidden = !settings.showWeather;
    ui.clockOverlay.hidden = !settings.showDateTime;

    ui.photoA.classList.remove("visible");
    ui.photoB.classList.remove("visible");
    activeImage = ui.photoA;
    ui.singleView.hidden = settings.displayMode !== "single";
    ui.mosaicView.hidden = settings.displayMode !== "mosaic";

    if (settings.displayMode === "single") {
      ui.photoA.src = slideshowPhotos[currentIndex].url;
      requestAnimationFrame(() => ui.photoA.classList.add("visible"));
    } else {
      renderMosaic();
    }

    updateClock();
    clearInterval(clockTimer);
    clockTimer = setInterval(updateClock, 1000);
    clearInterval(slideshowTimer);
    slideshowTimer = setInterval(advanceSlide, Math.max(15, Number(settings.duration) || 60) * 1000);
    clearInterval(weatherTimer);
    if (settings.showWeather) {
      updateWeather();
      weatherTimer = setInterval(updateWeather, WEATHER_REFRESH_MS);
    }
    enterFullscreen();
    requestWakeLock();
  }

  async function stopSlideshow() {
    isRunning = false;
    clearInterval(slideshowTimer);
    clearInterval(clockTimer);
    clearInterval(weatherTimer);
    slideshowTimer = clockTimer = weatherTimer = null;
    setControlsVisible(false);
    await releaseWakeLock();
    await exitFullscreen();
    releasePhotoURLs();
    ui.slideshow.hidden = true;
    ui.setup.hidden = false;
    document.body.classList.remove("is-slideshow");
  }

  function advanceSlide() {
    if (!isRunning || !slideshowPhotos.length) return;
    if (settings.displayMode === "mosaic") {
      renderMosaic();
      return;
    }
    currentIndex = (currentIndex + 1) % slideshowPhotos.length;
    const incoming = activeImage === ui.photoA ? ui.photoB : ui.photoA;
    const outgoing = activeImage;
    incoming.classList.remove("visible");
    incoming.src = slideshowPhotos[currentIndex].url;
    requestAnimationFrame(() => requestAnimationFrame(() => {
      incoming.classList.add("visible");
      outgoing.classList.remove("visible");
      activeImage = incoming;
    }));
  }

  function renderMosaic() {
    if (!slideshowPhotos.length) return;
    const width = Math.max(1, ui.stage.clientWidth);
    const height = Math.max(1, ui.stage.clientHeight);
    const count = Math.min(slideshowPhotos.length, slideshowPhotos.length < 6 ? slideshowPhotos.length : 6 + Math.floor(Math.random() * 9));
    const selected = shuffle(slideshowPhotos).slice(0, count);
    const groups = [];
    let index = 0;
    while (index < selected.length) {
      const remaining = selected.length - index;
      const perRow = remaining <= 2 ? remaining : (Math.random() < 0.5 ? 2 : 3);
      groups.push(selected.slice(index, index + perRow));
      index += perRow;
    }
    const gap = 3;
    let naturalHeights = groups.map((group) => {
      const aspectTotal = group.reduce((sum, photo) => sum + photo.aspect, 0);
      return (width - gap * (group.length - 1)) / Math.max(aspectTotal, 0.01);
    });
    const naturalTotal = naturalHeights.reduce((sum, value) => sum + value, 0);
    const availableHeight = Math.max(1, height - gap * (groups.length - 1));
    const scale = naturalTotal > 0 ? availableHeight / naturalTotal : 1;
    naturalHeights = naturalHeights.map((value) => value * scale);

    const fragment = document.createDocumentFragment();
    groups.forEach((group, rowIndex) => {
      const row = document.createElement("div");
      row.className = "mosaic-row";
      row.style.height = `${naturalHeights[rowIndex]}px`;
      group.forEach((photo) => {
        const image = document.createElement("img");
        image.src = photo.url;
        image.alt = "";
        image.draggable = false;
        image.style.flex = `${photo.aspect} 1 0%`;
        row.append(image);
      });
      fragment.append(row);
    });
    ui.mosaicView.replaceChildren(fragment);
  }

  function updateClock() {
    const now = new Date();
    ui.clockTime.textContent = new Intl.DateTimeFormat(undefined, { hour: "2-digit", minute: "2-digit" }).format(now);
    ui.clockDate.textContent = new Intl.DateTimeFormat(undefined, { weekday: "long", day: "numeric", month: "long" }).format(now);
  }

  function weatherDetails(code) {
    if (code === 0) return { glyph: "☀", label: "Clear sky" };
    if (code === 1) return { glyph: "🌤", label: "Mostly clear" };
    if (code === 2) return { glyph: "⛅", label: "Partly cloudy" };
    if (code === 3) return { glyph: "☁", label: "Overcast" };
    if (code === 45 || code === 48) return { glyph: "🌫", label: "Fog" };
    if ([51, 53, 55].includes(code)) return { glyph: "🌦", label: "Drizzle" };
    if ([61, 63, 65, 80, 81, 82].includes(code)) return { glyph: "🌧", label: "Rain" };
    if ([71, 73, 75, 77, 85, 86].includes(code)) return { glyph: "🌨", label: "Snow" };
    if ([95, 96, 99].includes(code)) return { glyph: "⛈", label: "Thunderstorm" };
    return { glyph: "☁", label: "Cloudy" };
  }

  function usesFahrenheit() {
    const language = (navigator.language || "").toLowerCase();
    return language === "en-us" || language.endsWith("-us") || language === "en-bz" || language === "en-ky";
  }

  function updateWeatherUI(data) {
    const details = weatherDetails(data.weather_code);
    const unit = usesFahrenheit() ? "°F" : "°C";
    ui.temperature.textContent = `${Math.round(data.temperature_2m)}${unit}`;
    ui.weatherCondition.textContent = details.label;
    ui.weatherGlyph.textContent = details.glyph;
  }

  async function updateWeather() {
    if (!settings.showWeather || !navigator.geolocation) {
      ui.weatherCondition.textContent = "Location unavailable";
      return;
    }
    if (!window.isSecureContext) {
      ui.weatherCondition.textContent = "Secure connection required";
      return;
    }
    ui.weatherCondition.textContent = cachedWeather ? cachedWeather.label : "Finding your location…";
    navigator.geolocation.getCurrentPosition(async (position) => {
      try {
        const temperatureUnit = usesFahrenheit() ? "fahrenheit" : "celsius";
        const params = new URLSearchParams({
          latitude: String(position.coords.latitude),
          longitude: String(position.coords.longitude),
          current: "temperature_2m,weather_code",
          temperature_unit: temperatureUnit
        });
        const response = await fetch(`https://api.open-meteo.com/v1/forecast?${params.toString()}`, { cache: "no-store" });
        if (!response.ok) throw new Error("Weather service unavailable");
        const json = await response.json();
        if (!json.current || typeof json.current.temperature_2m !== "number") throw new Error("Weather data unavailable");
        updateWeatherUI(json.current);
        cachedWeather = { label: weatherDetails(json.current.weather_code).label };
      } catch (error) {
        console.warn("Weather update failed:", error);
        ui.weatherCondition.textContent = cachedWeather?.label || "Weather unavailable";
      }
    }, (error) => {
      const message = error.code === error.PERMISSION_DENIED ? "Location permission denied" : "Location unavailable";
      ui.weatherCondition.textContent = cachedWeather?.label || message;
    }, { enableHighAccuracy: false, timeout: 12000, maximumAge: 15 * 60 * 1000 });
  }

  function handleStagePointerUp(event) {
    if (event.target.closest("button")) return;
    const now = Date.now();
    if (now - lastTapAt < 310) {
      clearTimeout(tapTimer);
      lastTapAt = 0;
      advanceSlide();
      return;
    }
    lastTapAt = now;
    clearTimeout(tapTimer);
    tapTimer = setTimeout(() => {
      setControlsVisible(!controlsVisible);
      lastTapAt = 0;
    }, 310);
  }

  function updateOfflineStatus() {
    if ("serviceWorker" in navigator && window.isSecureContext) {
      ui.offlineStatus.textContent = "Offline-ready after first visit";
    } else {
      ui.offlineStatus.textContent = "Offline mode needs HTTPS or localhost";
    }
  }

  function setupInstallPrompt() {
    window.addEventListener("beforeinstallprompt", (event) => {
      event.preventDefault();
      deferredInstallPrompt = event;
      ui.install.hidden = false;
    });
    ui.install.addEventListener("click", async () => {
      if (!deferredInstallPrompt) return;
      deferredInstallPrompt.prompt();
      await deferredInstallPrompt.userChoice.catch(() => null);
      deferredInstallPrompt = null;
      ui.install.hidden = true;
    });
    window.addEventListener("appinstalled", () => {
      deferredInstallPrompt = null;
      ui.install.hidden = true;
      showToast("Photo Frame has been installed");
    });
  }

  ui.addPhotos.addEventListener("click", () => ui.photoFiles.click());
  ui.addFolder.addEventListener("click", () => ui.folderFiles.click());
  ui.photoFiles.addEventListener("change", (event) => importFiles(event.target.files));
  ui.folderFiles.addEventListener("change", (event) => importFiles(event.target.files));
  ui.clearPhotos.addEventListener("click", async () => {
    if (!window.confirm("Remove all photos saved in Photo Frame on this device? This cannot be undone.")) return;
    try {
      await deleteAllPhotos();
      await updatePhotoUI();
      ui.photoStatus.textContent = "All locally saved photos have been removed.";
      showToast("Photo collection cleared");
    } catch (error) {
      showToast(error.message || "Could not remove the photos");
    }
  });

  document.querySelectorAll("[data-mode]").forEach((button) => {
    button.addEventListener("click", () => setDisplayMode(button.dataset.mode));
  });
  ui.duration.addEventListener("change", () => {
    settings.duration = Number(ui.duration.value) || 60;
    saveSettings();
    if (isRunning) {
      clearInterval(slideshowTimer);
      slideshowTimer = setInterval(advanceSlide, settings.duration * 1000);
    }
  });
  ui.showDateTime.addEventListener("change", () => {
    settings.showDateTime = ui.showDateTime.checked;
    ui.clockOverlay.hidden = !settings.showDateTime;
    saveSettings();
  });
  ui.showWeather.addEventListener("change", () => {
    settings.showWeather = ui.showWeather.checked;
    ui.weatherOverlay.hidden = !settings.showWeather;
    saveSettings();
    if (settings.showWeather && isRunning) {
      updateWeather();
      clearInterval(weatherTimer);
      weatherTimer = setInterval(updateWeather, WEATHER_REFRESH_MS);
    } else {
      clearInterval(weatherTimer);
    }
  });
  ui.start.addEventListener("click", startSlideshow);
  ui.exit.addEventListener("click", stopSlideshow);
  ui.stage.addEventListener("pointerup", handleStagePointerUp);

  document.addEventListener("keydown", (event) => {
    if (!isRunning) return;
    if (event.key === "Escape") stopSlideshow();
    if (event.key === "ArrowRight" || event.key === " ") {
      event.preventDefault();
      advanceSlide();
    }
  });

  document.addEventListener("visibilitychange", () => {
    if (!isRunning) return;
    if (document.visibilityState === "visible") requestWakeLock();
    else releaseWakeLock();
  });

  window.addEventListener("resize", () => {
    if (isRunning && settings.displayMode === "mosaic") renderMosaic();
  });

  async function initialize() {
    syncSettingsToUI();
    updateOfflineStatus();
    setupInstallPrompt();
    try {
      await updatePhotoUI();
    } catch (error) {
      console.error(error);
      ui.photoStatus.textContent = error.message || "Local photo storage is unavailable in this browser.";
      ui.start.disabled = true;
    }
    if ("serviceWorker" in navigator && window.isSecureContext) {
      window.addEventListener("load", () => {
        navigator.serviceWorker.register("./sw.js").catch((error) => console.warn("Service worker registration failed:", error));
      }, { once: true });
    }
  }

  initialize();
})();
