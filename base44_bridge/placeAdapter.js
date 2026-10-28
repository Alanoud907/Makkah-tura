/** Missing/invalid values remain null. No inferred hotel stars or distances. */
export function placeId(value) {
  const text = typeof value === 'number' || typeof value === 'string' ? String(value) : '';
  if (!/^[1-9]\d*$/.test(text) || !Number.isSafeInteger(Number(text))) {
    throw new TypeError('A positive, safe integer MariaDB place ID is required.');
  }
  return text;
}

function text(value) {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function number(value, min, max, integer = false) {
  if (typeof value !== 'number' &&
      !(typeof value === 'string' && /^[-+]?(?:\d+(?:\.\d*)?|\.\d+)$/.test(value.trim()))) return null;
  const result = Number(value);
  return Number.isFinite(result) && result >= min && result <= max &&
    (!integer || Number.isSafeInteger(result)) ? result : null;
}

export function webUrl(value) {
  const input = text(value);
  if (!input) return null;
  try {
    const url = new URL(input);
    if (url.protocol !== 'https:' || url.username || url.password ||
        ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname)) return null;
    return url.href;
  } catch { return null; }
}

export function adaptPlace(raw, { locale = 'ar', categoryMap = {} } = {}) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new TypeError('Invalid place record.');
  const localized = key => locale === 'en'
    ? text(raw[`${key}_en`]) ?? text(raw[key]) : text(raw[key]);
  const lat = number(raw.latitude, -90, 90);
  const lng = number(raw.longitude, -180, 180);
  const images = [...new Set([raw.image, ...(Array.isArray(raw.images) ? raw.images : [])]
    .map(webUrl).filter(Boolean))];
  const category = text(raw.category);
  return {
    id: placeId(raw.id),
    name: localized('name'), description: localized('description'), address: localized('address'),
    category: Object.hasOwn(categoryMap, category) ? categoryMap[category] : category,
    lat: lat !== null && lng !== null ? lat : null,
    lng: lat !== null && lng !== null ? lng : null,
    image_url: images[0] ?? null, images,
    rating: number(raw.rating, 0, 5),
    review_count: number(raw.review_count, 0, Number.MAX_SAFE_INTEGER, true),
    star_rating: number(raw.star_rating, 1, 5, true),
    distance_from_haram: number(raw.distance_from_haram, 0, Number.MAX_VALUE),
    website_url: webUrl(raw.website_url),
  };
}
