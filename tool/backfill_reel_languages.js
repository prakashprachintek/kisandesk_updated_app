// One-time backfill: adds the `language` field to every existing `reels`
// doc that predates it (i.e. everything migrated/fetched before this
// field existed). Safe to re-run — only touches docs missing `language`.
//
// Usage:
//   node backfill_reel_languages.js --key=serviceAccountKey.json --youtube-key=YOUR_YOUTUBE_API_KEY

const path = require('path');
const https = require('https');
const { initializeApp, cert } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { detectLanguage } = require('./detect_language');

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

async function fetchLanguageSignals(apiKey, ids) {
  const params = new URLSearchParams({
    part: 'snippet',
    id: ids.join(','),
    key: apiKey,
  });
  const data = await getJson(
    `https://www.googleapis.com/youtube/v3/videos?${params}`
  );
  const signals = new Map();
  for (const item of data.items || []) {
    signals.set(item.id, {
      defaultAudioLanguage: item.snippet && item.snippet.defaultAudioLanguage,
      defaultLanguage: item.snippet && item.snippet.defaultLanguage,
    });
  }
  return signals;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));

  const firebaseKeyPath = args.key || process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (!firebaseKeyPath) {
    console.error('Missing Firebase service account key. Pass --key=path/to/serviceAccountKey.json.');
    process.exit(1);
  }
  const youtubeApiKey = args['youtube-key'] || process.env.YOUTUBE_API_KEY;
  if (!youtubeApiKey) {
    console.error('Missing YouTube API key. Pass --youtube-key=XXX or set YOUTUBE_API_KEY.');
    process.exit(1);
  }
  const dryRun = args['dry-run'] === 'true';

  const app = initializeApp({
    credential: cert(require(path.resolve(firebaseKeyPath))),
  });
  const db = getFirestore(app);
  const collection = db.collection('reels');

  const snapshot = await collection.get();
  const missing = snapshot.docs.filter((d) => !d.data().language);
  console.log(`Total clips: ${snapshot.size}. Missing language: ${missing.length}`);

  if (missing.length === 0) {
    console.log('Nothing to backfill.');
    return;
  }

  const counts = {};
  for (let i = 0; i < missing.length; i += 50) {
    const chunk = missing.slice(i, i + 50);
    const ids = chunk.map((d) => d.id);
    // Video may since have gone private/removed — fall back to a bare
    // script/title-only detection (no API signals) in that case, rather
    // than skipping the doc entirely.
    const signals = await fetchLanguageSignals(youtubeApiKey, ids);

    const batch = db.batch();
    for (const doc of chunk) {
      const s = signals.get(doc.id) || {};
      const language = detectLanguage({
        title: doc.data().label,
        defaultAudioLanguage: s.defaultAudioLanguage,
        defaultLanguage: s.defaultLanguage,
      });
      counts[language] = (counts[language] || 0) + 1;
      if (!dryRun) batch.update(doc.ref, { language });
    }
    if (!dryRun) await batch.commit();
    console.log(`Processed ${Math.min(i + 50, missing.length)}/${missing.length}`);
  }

  console.log(dryRun ? 'Dry run — would set:' : 'Backfilled:', counts);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
