// Fetches farmer-relevant YouTube Shorts via the YouTube Data API v3 and
// writes new, embeddable, de-duplicated clips straight into the `reels`
// Firestore collection — the app picks them up on its next load, no app
// release needed.
//
// Usage:
//   node fetch_youtube_reels.js --key=path/to/serviceAccountKey.json \
//     --youtube-key=YOUR_YOUTUBE_API_KEY \
//     --query="farming shorts,krishi shorts" --max=50
//
// --key is a Firebase service account key (Firebase Console -> Project
// Settings -> Service Accounts -> Generate new private key). --youtube-key
// can also be set via the YOUTUBE_API_KEY env var. Neither should ever be
// committed — see .gitignore.
//
// When --query is omitted, the default search plan below is used instead
// — 8 Kannada-relevance queries + 2 general ones (an 80/20 split), plus a
// hard cap after fetching (--kn-ratio, default 0.8) that trims the
// non-Kannada share of *each run's own new additions* down to that ratio.
// The two together are what keeps new content ~80% Kannada; passing an
// explicit --query bypasses the default query plan (so it's *not*
// relevance-biased toward Kannada) but the --kn-ratio cap still applies
// unless you pass --kn-ratio=0.

const path = require('path');
const https = require('https');
const { initializeApp, cert, getApps } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { detectLanguage } = require('./detect_language');
const { isAgricultureRelevant } = require('./is_agriculture_relevant');

// regionCode=IN + relevanceLanguage=kn nudges YouTube's search ranking
// toward Kannada-language results without strictly filtering to them (the
// API has no hard language filter for search) — it's a bias, not a
// guarantee, which is why _applyLanguageRatio() below enforces the actual
// ratio on what's accepted.
const DEFAULT_QUERY_GROUPS = [
  { query: 'ಕೃಷಿ ಶಾರ್ಟ್ಸ್', relevanceLanguage: 'kn' },
  { query: 'ರೈತರ ಶಾರ್ಟ್ಸ್', relevanceLanguage: 'kn' },
  { query: 'ಕೃಷಿ ಮಾಹಿತಿ', relevanceLanguage: 'kn' },
  { query: 'ತೋಟಗಾರಿಕೆ ಶಾರ್ಟ್ಸ್', relevanceLanguage: 'kn' },
  { query: 'ಸಾವಯವ ಕೃಷಿ', relevanceLanguage: 'kn' },
  { query: 'ಹೈನುಗಾರಿಕೆ ಶಾರ್ಟ್ಸ್', relevanceLanguage: 'kn' },
  { query: 'ಕುರಿ ಮೇಕೆ ಸಾಕಣೆ', relevanceLanguage: 'kn' },
  { query: 'ತರಕಾರಿ ಬೆಳೆ ಶಾರ್ಟ್ಸ್', relevanceLanguage: 'kn' },
  { query: 'farming shorts', relevanceLanguage: null },
  { query: 'agriculture india shorts', relevanceLanguage: null },
];

function parseArgs(argv) {
  const out = {};
  for (const a of argv) {
    if (!a.startsWith('--')) continue;
    const eq = a.indexOf('=');
    if (eq === -1) out[a.slice(2)] = true;
    else out[a.slice(2, eq)] = a.slice(eq + 1);
  }
  return out;
}

function getJson(url) {
  return new Promise((resolve, reject) => {
    https
      .get(url, (res) => {
        let body = '';
        res.on('data', (chunk) => (body += chunk));
        res.on('end', () => {
          if (res.statusCode !== 200) {
            reject(new Error(`HTTP ${res.statusCode} for ${url}\n${body}`));
            return;
          }
          try {
            resolve(JSON.parse(body));
          } catch (e) {
            reject(e);
          }
        });
      })
      .on('error', reject);
  });
}

async function search(apiKey, query, maxResults, options = {}) {
  const ids = [];
  let pageToken;
  while (ids.length < maxResults) {
    const perPage = Math.min(50, maxResults - ids.length);
    const params = new URLSearchParams({
      part: 'snippet',
      q: query,
      type: 'video',
      videoDuration: 'short',
      maxResults: String(perPage),
      safeSearch: 'strict',
      key: apiKey,
    });
    if (options.relevanceLanguage) {
      params.set('relevanceLanguage', options.relevanceLanguage);
    }
    if (options.regionCode) params.set('regionCode', options.regionCode);
    if (pageToken) params.set('pageToken', pageToken);

    const data = await getJson(
      `https://www.googleapis.com/youtube/v3/search?${params}`
    );
    const items = data.items || [];
    for (const item of items) {
      if (item.id && item.id.videoId) ids.push(item.id.videoId);
    }
    pageToken = data.nextPageToken;
    if (!pageToken || items.length === 0) break;
  }
  return ids;
}

function isoDurationSeconds(iso) {
  const m = /^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$/.exec(iso || '');
  if (!m) return Infinity;
  const h = parseInt(m[1] || '0', 10);
  const mi = parseInt(m[2] || '0', 10);
  const s = parseInt(m[3] || '0', 10);
  return h * 3600 + mi * 60 + s;
}

async function checkEmbeddable(apiKey, ids) {
  const params = new URLSearchParams({
    part: 'status,snippet,contentDetails',
    id: ids.join(','),
    key: apiKey,
  });
  const data = await getJson(
    `https://www.googleapis.com/youtube/v3/videos?${params}`
  );
  const results = [];
  let rejectedOffTopic = 0;
  for (const item of data.items || []) {
    const status = item.status || {};
    if (!status.embeddable || status.privacyStatus !== 'public') continue;
    const duration = item.contentDetails && item.contentDetails.duration;
    if (duration && isoDurationSeconds(duration) > 60) continue;
    const title = (item.snippet && item.snippet.title) || 'Reel';
    const description = (item.snippet && item.snippet.description) || '';
    if (!isAgricultureRelevant(title, description)) {
      rejectedOffTopic++;
      continue;
    }
    results.push({
      id: item.id,
      label: title,
      language: detectLanguage({
        title,
        defaultAudioLanguage: item.snippet && item.snippet.defaultAudioLanguage,
        defaultLanguage: item.snippet && item.snippet.defaultLanguage,
      }),
    });
  }
  return { results, rejectedOffTopic };
}

// Trims the non-Kannada share of `accepted` down to `ratio` (default
// 0.8 Kannada / 0.2 other) for *this run's own additions*. Never
// discards Kannada candidates — only caps how many non-Kannada ones ride
// along with them, so a run that happens to find very little Kannada
// content also adds very little of anything else that day, rather than
// diluting the catalogue's language mix.
function applyLanguageRatio(accepted, ratio) {
  if (!ratio || ratio <= 0) return accepted;
  const kn = accepted.filter((c) => c.language === 'kn');
  const other = accepted.filter((c) => c.language !== 'kn');
  const maxOther = Math.floor((kn.length * (1 - ratio)) / ratio);
  return [...kn, ...other.slice(0, maxOther)];
}

// Reuses the default Firebase app across calls instead of re-initializing
// it every time — needed so this can be called repeatedly in one process
// (e.g. from api_server.js handling multiple requests), since
// initializeApp() throws if the default app already exists.
function getFirebaseApp(firebaseKeyPath) {
  const existing = getApps();
  if (existing.length > 0) return existing[0];
  return initializeApp({
    credential: cert(require(path.resolve(firebaseKeyPath))),
  });
}

// Core fetch-and-write logic, callable both from the CLI entry point below
// and from api_server.js. Takes the same options as the CLI flags (as a
// plain object, e.g. { key, 'youtube-key': '...', max: '50' }) and returns
// a summary object instead of printing a final report — callers decide
// whether to log it (CLI) or return it as JSON (API). Throws on error
// instead of calling process.exit, so a bad request doesn't kill a
// long-running server process.
async function runFetch(args) {
  const firebaseKeyPath = args.key || process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (!firebaseKeyPath) {
    throw new Error(
      'Missing Firebase service account key. Pass --key=path/to/serviceAccountKey.json.'
    );
  }
  const youtubeApiKey = args['youtube-key'] || process.env.YOUTUBE_API_KEY;
  if (!youtubeApiKey) {
    throw new Error(
      'Missing YouTube API key. Pass --youtube-key=XXX or set YOUTUBE_API_KEY.'
    );
  }

  const queryGroups = args.query
    ? args.query
        .split(',')
        .map((q) => q.trim())
        .filter(Boolean)
        .map((query) => ({ query, relevanceLanguage: null }))
    : DEFAULT_QUERY_GROUPS;
  const maxPerQuery = parseInt(args.max || '25', 10);
  const knRatio =
    args['kn-ratio'] !== undefined ? parseFloat(args['kn-ratio']) : 0.8;
  const dryRun = args['dry-run'] === 'true' || args['dry-run'] === true;

  const app = getFirebaseApp(firebaseKeyPath);
  const db = getFirestore(app);
  const collection = db.collection('reels');

  // Only doc IDs — cheap, no need to read the full label/addedAt fields
  // just to know what's already there.
  const existingSnapshot = await collection.select().get();
  const existingIds = new Set(existingSnapshot.docs.map((d) => d.id));
  console.log(`Existing clips in Firestore: ${existingIds.size}`);

  const candidateIds = new Set();
  let searchUnits = 0;
  for (const group of queryGroups) {
    const ids = await search(youtubeApiKey, group.query, maxPerQuery, {
      relevanceLanguage: group.relevanceLanguage,
      regionCode: 'IN',
    });
    searchUnits += 100 * Math.max(1, Math.ceil(ids.length / 50));
    const langTag = group.relevanceLanguage ? ` [${group.relevanceLanguage}]` : '';
    console.log(`Query "${group.query}"${langTag}: ${ids.length} results`);
    for (const id of ids) candidateIds.add(id);
  }

  const uniqueCandidates = [...candidateIds].filter((id) => !existingIds.has(id));
  console.log(`New unique candidates: ${uniqueCandidates.length}`);

  const accepted = [];
  let videosUnits = 0;
  let rejectedOffTopic = 0;
  for (let i = 0; i < uniqueCandidates.length; i += 50) {
    const batch = uniqueCandidates.slice(i, i + 50);
    videosUnits += 1;
    const { results, rejectedOffTopic: rejected } = await checkEmbeddable(
      youtubeApiKey,
      batch
    );
    accepted.push(...results);
    rejectedOffTopic += rejected;
  }

  console.log(
    `Embeddable public Shorts (<=60s), agriculture-relevant: ${accepted.length} ` +
      `(rejected ${rejectedOffTopic} as off-topic)`
  );
  console.log(
    `Approx quota used: ${searchUnits + videosUnits} units ` +
      `(search=${searchUnits}, videos=${videosUnits})`
  );

  const toWrite = applyLanguageRatio(accepted, knRatio);
  if (toWrite.length !== accepted.length) {
    console.log(
      `Language ratio cap (kn-ratio=${knRatio}): writing ${toWrite.length}/${accepted.length} ` +
        `(dropped ${accepted.length - toWrite.length} non-Kannada over the ratio cap for this run)`
    );
  }

  const summary = {
    existingClips: existingIds.size,
    newUniqueCandidates: uniqueCandidates.length,
    accepted: accepted.length,
    rejectedOffTopic,
    quotaUnits: searchUnits + videosUnits,
    droppedByLanguageRatio: accepted.length - toWrite.length,
    dryRun,
    written: 0,
    writtenClips: [],
  };

  if (toWrite.length === 0) {
    console.log('Nothing new to add.');
    return summary;
  }

  if (dryRun) {
    console.log('--- dry run: would write ---');
    for (const clip of toWrite) console.log(clip);
    summary.writtenClips = toWrite;
    return summary;
  }

  const BATCH_SIZE = 450;
  for (let i = 0; i < toWrite.length; i += BATCH_SIZE) {
    const chunk = toWrite.slice(i, i + BATCH_SIZE);
    const batch = db.batch();
    for (const clip of chunk) {
      batch.set(collection.doc(clip.id), {
        youtubeVideoId: clip.id,
        label: clip.label,
        language: clip.language,
        addedAt: FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
  console.log(`Wrote ${toWrite.length} new clips to Firestore.`);
  summary.written = toWrite.length;
  summary.writtenClips = toWrite;
  return summary;
}

if (require.main === module) {
  runFetch(parseArgs(process.argv.slice(2))).catch((err) => {
    console.error(err);
    process.exit(1);
  });
}

module.exports = { runFetch, getFirebaseApp };
