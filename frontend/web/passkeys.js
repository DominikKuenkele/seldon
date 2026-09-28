// The `passkeys` plugin talks to a global `PasskeyAuthenticator` on web. Its
// upstream bundle is only published as a GitHub release asset, so we provide
// the same small interface ourselves instead of loading third-party script.
(function () {
  function toBuffer(base64url) {
    const base64 = base64url.replace(/-/g, '+').replace(/_/g, '/');
    const padded = base64 + '='.repeat((4 - (base64.length % 4)) % 4);
    return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0)).buffer;
  }

  function toBase64url(buffer) {
    const bytes = new Uint8Array(buffer);
    let binary = '';
    for (const byte of bytes) binary += String.fromCharCode(byte);
    return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  }

  function withBuffers(credentials) {
    return (credentials || []).map((credential) => ({
      ...credential,
      id: toBuffer(credential.id),
    }));
  }

  function platformError(error) {
    const cancelled = error && error.name === 'NotAllowedError';
    return JSON.stringify({
      code: cancelled ? 'cancelled' : (error && error.name) || 'unknown',
      message: (error && error.message) || '',
      details: '',
    });
  }

  let abortController;

  window.PasskeyAuthenticator = {
    init() {},

    hasPasskeySupport() {
      return Boolean(window.PublicKeyCredential);
    },

    async isUserVerifyingPlatformAuthenticatorAvailable() {
      try {
        return await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable();
      } catch (_) {
        return undefined;
      }
    },

    async isConditionalMediationAvailable() {
      try {
        return await PublicKeyCredential.isConditionalMediationAvailable();
      } catch (_) {
        return undefined;
      }
    },

    async register(params) {
      try {
        const { publicKey } = JSON.parse(params);
        const credential = await navigator.credentials.create({
          publicKey: {
            ...publicKey,
            challenge: toBuffer(publicKey.challenge),
            user: { ...publicKey.user, id: toBuffer(publicKey.user.id) },
            excludeCredentials: withBuffers(publicKey.excludeCredentials),
          },
        });
        return JSON.stringify({
          id: credential.id,
          rawId: toBase64url(credential.rawId),
          type: credential.type,
          response: {
            clientDataJSON: toBase64url(credential.response.clientDataJSON),
            attestationObject: toBase64url(credential.response.attestationObject),
            transports: credential.response.getTransports
              ? credential.response.getTransports()
              : [],
          },
          clientExtensionResults: {},
        });
      } catch (error) {
        throw platformError(error);
      }
    },

    async login(params) {
      try {
        abortController = new AbortController();
        const { publicKey, mediation } = JSON.parse(params);
        const credential = await navigator.credentials.get({
          mediation,
          signal: abortController.signal,
          publicKey: {
            ...publicKey,
            challenge: toBuffer(publicKey.challenge),
            allowCredentials: withBuffers(publicKey.allowCredentials),
          },
        });
        const response = credential.response;
        return JSON.stringify({
          id: credential.id,
          rawId: toBase64url(credential.rawId),
          type: credential.type,
          response: {
            clientDataJSON: toBase64url(response.clientDataJSON),
            authenticatorData: toBase64url(response.authenticatorData),
            signature: toBase64url(response.signature),
            userHandle: response.userHandle ? toBase64url(response.userHandle) : '',
          },
          clientExtensionResults: {},
        });
      } catch (error) {
        throw platformError(error);
      }
    },

    cancelCurrentAuthenticatorOperation() {
      if (abortController) abortController.abort();
    },
  };
})();
