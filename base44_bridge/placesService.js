import { adaptPlace, placeId } from './placeAdapter.js';
import { FlaskApiError } from './flaskClient.js';

export function createPlacesService({ client, locale = 'ar', categoryMap = {},
  hotelCategories = ['فنادق', 'فندق', 'hotel', 'hotels'], distanceUnit = null } = {}) {
  if (!client || typeof client.get !== 'function') throw new TypeError('A Flask client is required.');
  const hotelValues = new Set(hotelCategories.map(value => value.trim().toLowerCase()));
  const adapterOptions = { locale, categoryMap };
  const collator = new Intl.Collator(locale, { numeric: true, sensitivity: 'base' });
  const contract = () => new FlaskApiError('CONTRACT', 'Unexpected places API data.');

  function sort(places, { orderBy = 'id', direction } = {}) {
    if (!['id', 'name', 'rating', 'star_rating', 'distance_from_haram'].includes(orderBy)) {
      throw new TypeError('Unsupported place sort field.');
    }
    const order = direction ?? (['rating', 'star_rating'].includes(orderBy) ? 'desc' : 'asc');
    if (!['asc', 'desc'].includes(order)) throw new TypeError('Sort direction must be asc or desc.');
    if (orderBy === 'distance_from_haram' &&
        (!['m', 'km'].includes(distanceUnit) || places.some(p => p.distance_from_haram === null))) {
      throw new FlaskApiError('DISTANCE_UNAVAILABLE',
        'Distance sorting requires every distance and an explicitly confirmed common unit.');
    }
    return [...places].sort((a, b) => {
      const x = a[orderBy], y = b[orderBy];
      if (x === null && y !== null) return 1;
      if (y === null && x !== null) return -1;
      let comparison = 0;
      if (x !== null && y !== null) {
        comparison = orderBy === 'name' ? collator.compare(x, y) : Number(x) - Number(y);
      }
      return comparison ? comparison * (order === 'asc' ? 1 : -1) : Number(a.id) - Number(b.id);
    });
  }

  async function load() {
    const data = await client.get('/places');
    if (!Array.isArray(data.places)) throw contract();
    let places;
    try { places = data.places.map(p => ({ raw: p, place: adaptPlace(p, adapterOptions) })); }
    catch { throw contract(); }
    if (new Set(places.map(p => p.place.id)).size !== places.length) throw contract();
    return places;
  }

  async function listPlaces(options = {}) {
    return sort((await load()).map(p => p.place), options);
  }

  async function listHotels(options = {}) {
    const rows = await load();
    return sort(rows.filter(({ raw }) => typeof raw.category === 'string' &&
      hotelValues.has(raw.category.trim().toLowerCase())).map(p => p.place), options);
  }

  async function getPlace(id) {
    const canonicalId = placeId(id);
    const data = await client.get(`/places/${canonicalId}`);
    let place;
    try { place = adaptPlace(data.place, adapterOptions); } catch { throw contract(); }
    if (place.id !== canonicalId) throw contract();
    return place;
  }
  return Object.freeze({ listPlaces, listHotels, getPlace });
}
