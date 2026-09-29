// Passkeys on web, answering the same calls as the Android channel: WebAuthn
// options and results travel as JSON with base64url-encoded binary fields.
// Failures come back as `{"error": "cancelled" | "unsupported" | "rejected"}`
// rather than being thrown, since thrown JS values reach Dart differently per
// compiler.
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

  function failure(error) {
    const code = !window.PublicKeyCredential
      ? 'unsupported'
      : error && error.name === 'NotAllowedError'
        ? 'cancelled'
        : 'rejected';
    return JSON.stringify({ error: code });
  }

  window.ShoppingPasskeys = {
    async create(optionsJson) {
      try {
        const publicKey = JSON.parse(optionsJson);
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
        return failure(error);
      }
    },

    async get(optionsJson) {
      try {
        const publicKey = JSON.parse(optionsJson);
        const credential = await navigator.credentials.get({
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
            userHandle: response.userHandle ? toBase64url(response.userHandle) : null,
          },
          clientExtensionResults: {},
        });
      } catch (error) {
        return failure(error);
      }
    },
  };
})();
