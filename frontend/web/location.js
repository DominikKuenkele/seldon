// Location on web, answering the same calls as the Android channel. Nothing is
// read unless the browser already granted permission; failures resolve to
// false / null rather than being thrown, as with passkeys.js.
(function () {
  const options = { enableHighAccuracy: true, timeout: 10000, maximumAge: 30000 };

  function read() {
    return new Promise((resolve) => {
      if (!navigator.geolocation) return resolve(null);
      navigator.geolocation.getCurrentPosition(
        (position) =>
          resolve({
            latitude: position.coords.latitude,
            longitude: position.coords.longitude,
            accuracy: position.coords.accuracy,
          }),
        () => resolve(null),
        options,
      );
    });
  }

  window.SeldonLocation = {
    async hasPermission() {
      try {
        const status = await navigator.permissions.query({ name: 'geolocation' });
        return status.state === 'granted';
      } catch (_) {
        return false;
      }
    },
    // Reading a position is what makes the browser ask.
    async requestPermission() {
      return (await read()) !== null;
    },
    async currentPosition() {
      return read();
    },
    // maximumAge 0: a cached fix can be tens of metres off.
    watchPosition(onFix) {
      if (!navigator.geolocation) return -1;
      return navigator.geolocation.watchPosition(
        (position) =>
          onFix({
            latitude: position.coords.latitude,
            longitude: position.coords.longitude,
            accuracy: position.coords.accuracy,
          }),
        () => {},
        { enableHighAccuracy: true, maximumAge: 0 },
      );
    },
    clearWatch(watch) {
      if (watch >= 0) navigator.geolocation.clearWatch(watch);
    },
  };
})();
