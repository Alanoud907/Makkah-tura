/** Public, read-only Flask transport. No tokens, secrets or SDK dependency. */
export class FlaskApiError extends Error {
  constructor(code, message, { status = null } = {}) {
    super(message);
    this.name = 'FlaskApiError';
    this.code = code;
    this.status = status;
  }
}

export function createFlaskClient({ baseUrl, timeoutMs = 10000,
  allowLocalHttp = false, fetchImpl = globalThis.fetch } = {}) {
  let base;
  try { base = new URL(baseUrl); } catch {
    throw new FlaskApiError('CONFIG', 'An explicit HTTPS API base URL is required.');
  }
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(base.hostname);
  const localDevelopment = allowLocalHttp && local;
  if (base.username || base.password || base.search || base.hash ||
      (base.protocol !== 'https:' && !(localDevelopment && base.protocol === 'http:')) ||
      (local && !localDevelopment)) {
    throw new FlaskApiError('CONFIG', 'Use HTTPS; loopback URLs require explicit local development mode.');
  }
  if (!Number.isFinite(timeoutMs) || timeoutMs <= 0 || typeof fetchImpl !== 'function') {
    throw new FlaskApiError('CONFIG', 'A positive timeout and fetch implementation are required.');
  }
  const prefix = base.href.replace(/\/+$/, '');

  async function get(path) {
    if (typeof path !== 'string' || !/^\/[A-Za-z0-9_][A-Za-z0-9_/-]*$/.test(path)) {
      throw new FlaskApiError('CONFIG', 'Only relative API paths are accepted.');
    }
    const controller = new AbortController();
    let timer;
    const timeout = new Promise((_, reject) => {
      timer = setTimeout(() => {
        controller.abort();
        reject(new FlaskApiError('TIMEOUT', 'API request timed out.'));
      }, timeoutMs);
    });
    const operation = async () => {
      const response = await fetchImpl(prefix + path, {
        method: 'GET', headers: { Accept: 'application/json' },
        credentials: 'omit', redirect: 'error', signal: controller.signal,
      });
      if (!response.ok) {
        throw new FlaskApiError(response.status === 404 ? 'NOT_FOUND' : 'HTTP',
          response.status === 404 ? 'Place not found.' : 'API request failed.',
          { status: response.status });
      }
      const contentType = response.headers.get('content-type') || '';
      if (!/^application\/(?:[\w.-]+\+)?json(?:\s*;|$)/i.test(contentType)) {
        throw new FlaskApiError('JSON', 'Expected a JSON API response.');
      }
      let data;
      try { data = await response.json(); } catch {
        throw new FlaskApiError('JSON', 'Invalid JSON API response.');
      }
      if (!data || typeof data !== 'object' || Array.isArray(data) || data.success !== true) {
        throw new FlaskApiError('API', 'API response did not report success.');
      }
      return data;
    };
    try {
      return await Promise.race([operation(), timeout]);
    } catch (error) {
      if (error instanceof FlaskApiError) throw error;
      throw new FlaskApiError('NETWORK', 'Unable to reach the API. Check connectivity and CORS.');
    } finally { clearTimeout(timer); }
  }
  return Object.freeze({ get });
}
