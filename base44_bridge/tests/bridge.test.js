import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createFlaskClient, FlaskApiError } from '../flaskClient.js';
import { adaptPlace, placeId, webUrl } from '../placeAdapter.js';
import { createPlacesService } from '../placesService.js';

// Every request below is handled in memory, never by global fetch.
const baseUrl = 'https://api.example.invalid';
const reply = (body, status = 200, type = 'application/json') =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': type } });
const record = (id, fields = {}) => ({ id, name: `مكان ${id}`, category: 'فنادق', ...fields });
function clientWith(fetchImpl, options = {}) {
  return createFlaskClient({ baseUrl, fetchImpl, ...options });
}
function serviceFor(rows, options = {}) {
  return createPlacesService({
    client: clientWith(async () => reply({ success: true, places: rows })), ...options,
  });
}
const codeIs = (code, status = null) => error => {
  assert.ok(error instanceof FlaskApiError);
  assert.equal(error.code, code);
  assert.equal(error.status, status);
  return true;
};

test('transport requires explicit API configuration; never defaults to localhost', () => {
  assert.throws(() => createFlaskClient(), codeIs('CONFIG'));
});
test('production rejects HTTP, loopback URLs and embedded credentials', () => {
  for (const url of ['http://api.example.invalid', 'http://127.0.0.1:5000',
    'https://localhost', 'https://user:secret@example.invalid',
    'https://example.invalid/?key=private', 'https://example.invalid/#private']) {
    assert.throws(() => createFlaskClient({ baseUrl: url }), codeIs('CONFIG'));
  }
});
test('HTTP is available only for explicit loopback development', async () => {
  const client = createFlaskClient({ baseUrl: 'http://127.0.0.1:5000', allowLocalHttp: true,
    fetchImpl: async () => reply({ success: true }) });
  assert.equal((await client.get('/places')).success, true);
  assert.throws(() => createFlaskClient({ baseUrl: 'http://example.invalid', allowLocalHttp: true }),
    codeIs('CONFIG'));
});
test('GET preserves API prefix and has no credentials or authorization', async () => {
  const client = clientWith(async (url, options) => {
    assert.equal(url, baseUrl + '/api/places');
    assert.equal(options.method, 'GET');
    assert.equal(options.credentials, 'omit');
    assert.deepEqual(options.headers, { Accept: 'application/json' });
    return reply({ success: true, places: [] });
  }, { baseUrl: baseUrl + '/api/' });
  assert.deepEqual(await client.get('/places'), { success: true, places: [] });
});
test('transport rejects cross-origin and traversal paths', async () => {
  const client = clientWith(() => { throw new Error('Must not fetch'); });
  for (const path of ['https://other.invalid/places', '//other.invalid/places', '/../secret', '/places?key=x']) {
    await assert.rejects(client.get(path), codeIs('CONFIG'));
  }
});
test('HTTP failures retain status without exposing the response body', async () => {
  for (const status of [401, 403, 500, 503]) {
    const client = clientWith(async () => reply({ error: 'private database detail' }, status));
    await assert.rejects(client.get('/places'), error => {
      codeIs('HTTP', status)(error);
      assert.ok(!error.message.includes('private'));
      return true;
    });
  }
});
test('missing place is a typed 404 even when server responds with HTML', async () => {
  const service = createPlacesService({ client: clientWith(async () =>
    new Response('<html>missing</html>', { status: 404 })) });
  await assert.rejects(service.getPlace(999), codeIs('NOT_FOUND', 404));
});
test('network and browser CORS failures are reported as NETWORK', async () => {
  const client = clientWith(async () => { throw new TypeError('Failed to fetch'); });
  await assert.rejects(client.get('/places'), codeIs('NETWORK'));
});
test('timeout aborts a pending fetch', async () => {
  let signal;
  const client = clientWith((_url, options) => {
    signal = options.signal;
    return new Promise(() => {});
  }, { timeoutMs: 15 });
  await assert.rejects(client.get('/places'), codeIs('TIMEOUT'));
  assert.equal(signal.aborted, true);
});
test('timeout also covers stalled response body parsing', async () => {
  const client = clientWith(async () => ({ ok: true, headers: new Headers({ 'content-type': 'application/json' }),
    json: () => new Promise(() => {}) }), { timeoutMs: 15 });
  await assert.rejects(client.get('/places'), codeIs('TIMEOUT'));
});
test('invalid JSON and HTML success responses are rejected', async () => {
  for (const response of [new Response('{broken', { headers: { 'content-type': 'application/json' } }),
    new Response('<html>fallback</html>', { headers: { 'content-type': 'text/html' } })]) {
    await assert.rejects(clientWith(async () => response).get('/places'), codeIs('JSON'));
  }
});
test('success false, missing envelope and arrays are rejected', async () => {
  for (const body of [{ success: false }, {}, [], null]) {
    await assert.rejects(clientWith(async () => reply(body)).get('/places'), codeIs('API'));
  }
});
test('adapter maps numeric strings and keeps hotel stars separate from user ratings', () => {
  const place = adaptPlace(record(1, { latitude: '21.42', longitude: '39.82', rating: '4.7', review_count: '12' }));
  assert.equal(place.id, '1');
  assert.equal(place.lat, 21.42);
  assert.equal(place.lng, 39.82);
  assert.equal(place.rating, 4.7);
  assert.equal(place.review_count, 12);
  assert.equal(place.star_rating, null);
  assert.equal(place.distance_from_haram, null);
  assert.equal(place.website_url, null);
});
test('adapter exposes all required fields without inventing missing values', () => {
  const place = adaptPlace({ id: 1 });
  const fields = ['id', 'name', 'description', 'address', 'category', 'lat', 'lng',
    'image_url', 'rating', 'review_count', 'star_rating', 'distance_from_haram', 'website_url'];
  for (const field of fields) {
    assert.ok(Object.hasOwn(place, field));
    if (field !== 'id') assert.equal(place[field], null);
  }
});
test('zero coordinates are legitimate; invalid or incomplete pairs stay null', () => {
  assert.equal(adaptPlace(record(1, { latitude: 0, longitude: 0 })).lat, 0);
  for (const fields of [{ latitude: 21 }, { latitude: 91, longitude: 39 },
    { latitude: ' ', longitude: 39 }, { latitude: false, longitude: 39 },
    { latitude: 'NaN', longitude: 39 }, { latitude: 21, longitude: Infinity }]) {
    const place = adaptPlace(record(1, fields));
    assert.equal(place.lat, null);
    assert.equal(place.lng, null);
  }
});
test('invalid ratings, counts, stars and distances are not coerced to plausible values', () => {
  const place = adaptPlace(record(1, { rating: 9, review_count: -1, star_rating: 4.7, distance_from_haram: -4 }));
  for (const key of ['rating', 'review_count', 'star_rating', 'distance_from_haram']) assert.equal(place[key], null);
  assert.equal(adaptPlace(record(1, { rating: 0, review_count: 0 })).rating, 0);
});
test('image handling rejects empty, asset, relative, file, data and HTTP paths', () => {
  for (const image of ['', 'assets/a.png', '/Users/aa/a.png', '/assets/a.png',
    'file:///a.png', 'data:image/png;base64,AA', 'javascript:alert(1)',
    'http://example.invalid/a.png', 'https://localhost/a.png']) {
    assert.equal(adaptPlace(record(1, { image })).image_url, null);
  }
});
test('adapter uses valid HTTPS gallery image after invalid main image and deduplicates', () => {
  const place = adaptPlace(record(1, { image: 'assets/local.png',
    images: ['', 'https://images.example.invalid/a.jpg', 'https://images.example.invalid/a.jpg'] }));
  assert.equal(place.image_url, 'https://images.example.invalid/a.jpg');
  assert.deepEqual(place.images, ['https://images.example.invalid/a.jpg']);
});
test('localized text falls back to real Arabic data; category mapping is explicit', () => {
  const place = adaptPlace(record(1, { name_en: 'Hotel', description: 'وصف', address: 'عنوان' }),
    { locale: 'en', categoryMap: { 'فنادق': 'hotel' } });
  assert.equal(place.name, 'Hotel');
  assert.equal(place.description, 'وصف');
  assert.equal(place.category, 'hotel');
});
test('IDs reject Base44 IDs, injection strings, unsafe numbers and invalid integers', () => {
  for (const id of ['abc123', '../1', '1?x=y', 0, -1, 1.5, Number.MAX_SAFE_INTEGER + 1, null]) {
    assert.throws(() => placeId(id), TypeError);
  }
});
test('website URLs require HTTPS and do not accept credentials', () => {
  assert.equal(webUrl('https://hotel.example.invalid'), 'https://hotel.example.invalid/');
  assert.equal(webUrl('https://user:private@hotel.example.invalid'), null);
});
test('lists are sorted by numeric ID by default, not by distance', async () => {
  const places = await serviceFor([record(10), record(2), record(1)]).listPlaces();
  assert.deepEqual(places.map(p => p.id), ['1', '2', '10']);
});
test('hotels filter source categories and support explicit category mappings', async () => {
  const service = serviceFor([record(3, { category: 'مساجد' }), record(2, { category: 'Hotel' }), record(1)],
    { categoryMap: { 'فنادق': 'hotel' } });
  assert.deepEqual((await service.listHotels()).map(p => p.id), ['1', '2']);
  assert.equal((await service.listHotels())[0].category, 'hotel');
});
test('rating sort is descending, null last, and stable by ID for ties', async () => {
  const places = await serviceFor([record(4), record(3, { rating: 5 }),
    record(2, { rating: 4 }), record(1, { rating: 5 })]).listPlaces({ orderBy: 'rating' });
  assert.deepEqual(places.map(p => p.id), ['1', '3', '2', '4']);
});
test('name and hotel-star sorts are supported without substituting user ratings', async () => {
  const service = serviceFor([record(2, { name: 'Beta', rating: 5 }),
    record(1, { name: 'Alpha', star_rating: 4 })]);
  assert.deepEqual((await service.listPlaces({ orderBy: 'name' })).map(p => p.id), ['1', '2']);
  assert.deepEqual((await service.listHotels({ orderBy: 'star_rating' })).map(p => p.id), ['1', '2']);
});
test('distance sort refuses absent distances or unconfirmed units', async () => {
  await assert.rejects(serviceFor([record(1)]).listHotels({ orderBy: 'distance_from_haram' }),
    codeIs('DISTANCE_UNAVAILABLE'));
  await assert.rejects(serviceFor([record(1, { distance_from_haram: 1 })])
    .listPlaces({ orderBy: 'distance_from_haram' }), codeIs('DISTANCE_UNAVAILABLE'));
  await assert.rejects(serviceFor([record(1), record(2, { distance_from_haram: 1 })], { distanceUnit: 'km' })
    .listPlaces({ orderBy: 'distance_from_haram' }), codeIs('DISTANCE_UNAVAILABLE'));
});
test('distance sort works only with complete distances in confirmed common units', async () => {
  const service = serviceFor([record(1, { distance_from_haram: 2 }), record(2, { distance_from_haram: 0.5 })],
    { distanceUnit: 'km' });
  assert.deepEqual((await service.listHotels({ orderBy: 'distance_from_haram' })).map(p => p.id), ['2', '1']);
});
test('getPlace calls detail endpoint and matches the adapted list record', async () => {
  const raw = record(1, { latitude: '21.4', longitude: '39.8' });
  const service = createPlacesService({ client: clientWith(async url =>
    reply(url.endsWith('/places/1') ? { success: true, place: raw } : { success: true, places: [raw] })) });
  assert.deepEqual(await service.getPlace('1'), (await service.listPlaces())[0]);
});
test('getPlace rejects wrong response identity or missing place', async () => {
  for (const place of [record(2), null]) {
    const service = createPlacesService({ client: clientWith(async () => reply({ success: true, place })) });
    await assert.rejects(service.getPlace(1), codeIs('CONTRACT'));
  }
});
test('malformed lists and duplicate IDs fail rather than mixing data sources', async () => {
  for (const rows of [null, {}, [record(1), record(1)], [{ name: 'Missing ID' }]]) {
    await assert.rejects(serviceFor(rows).listPlaces(), codeIs('CONTRACT'));
  }
});
test('invalid getPlace IDs fail before any request', async () => {
  let calls = 0;
  const service = createPlacesService({ client: { get() { calls++; } } });
  await assert.rejects(service.getPlace('../1'), TypeError);
  assert.equal(calls, 0);
});
test('empty API list stays empty; unknown sort arguments fail explicitly', async () => {
  const service = serviceFor([]);
  assert.deepEqual(await service.listPlaces(), []);
  await assert.rejects(service.listPlaces({ orderBy: 'invented' }), TypeError);
  await assert.rejects(service.listPlaces({ direction: 'sideways' }), TypeError);
});
