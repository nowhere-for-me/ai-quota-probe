// Body of callAsyncJavaScript; origin, path and fields are native arguments.
try {
  if (location.origin !== origin) return null;
  const endpoint = new URL(path, origin);
  if (endpoint.origin !== origin) return null;
  const r = await fetch(endpoint.href, {
    method: 'GET', mode: 'same-origin', credentials: 'same-origin',
    redirect: 'error', cache: 'no-store', referrerPolicy: 'no-referrer'
  });
  const values = Object.create(null);
  if (r.ok) {
    try {
      const json = await r.json();
      for (const field of fields) {
        let value = json;
        for (const part of field.split('.')) {
          value = value && typeof value === 'object' ? value[part] : undefined;
        }
        if (typeof value === 'string' && /^-?\d+(\.\d+)?$/.test(value.trim())) {
          value = Number(value);
        }
        if (typeof value === 'number' && Number.isFinite(value)) values[field] = value;
      }
    } catch (_) { /* HTML, error bodies and unrecognized JSON are not relayed. */ }
  }
  return JSON.stringify({status: r.status, values});
} catch (_) {
  return null;
}
