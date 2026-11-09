// One-time cleanup: finds every Firestore `reels` doc still carrying a
// generic "Reel_N" label (from the original bulk import, before we had
// real titles) and replaces it with the video's actual YouTube title.
//
// Usage:
//   node rename_generic_reel_labels.js --key=serviceAccountKey.json --youtube-key=YOUR_YOUTUBE_API_KEY
//
// Safe to re-run — it only touches docs whose label still matches
// /^Reel_\d+$/, so already-renamed docs are left alone.

const path = require('path');
const https = require('https');
const { initializeApp, cert } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');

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

async function fetchTitles(apiKey, ids) {
  const params = new URLSearchParams({
    part: 'snippet',
    id: ids.join(','),
    key: apiKey,
  });
  const data = await getJson(
    `https://www.googleapis.com/youtube/v3/videos?${params}`
  );
  const titles = new Map();
  for (const item of data.items || []) {
    if (item.snippet && item.snippet.title) {
      titles.set(item.id, item.snippet.title);
    }
  }
  return titles;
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
  const generic = snapshot.docs.filter((d) => /^Reel_\d+$/.test(d.data().label || ''));
  console.log(`Total clips: ${snapshot.size}. Generic "Reel_N" labels: ${generic.length}`);

  if (generic.length === 0) {
    console.log('Nothing to rename.');
    return;
  }

  let renamed = 0;
  let notFound = 0;
  for (let i = 0; i < generic.length; i += 50) {
    const chunk = generic.slice(i, i + 50);
    const ids = chunk.map((d) => d.id);
    const titles = await fetchTitles(youtubeApiKey, ids);

    if (dryRun) {
      for (const doc of chunk) {
        const title = titles.get(doc.id);
        console.log(`${doc.id}: "${doc.data().label}" -> ${title ? `"${title}"` : '(not found, would skip)'}`);
      }
      continue;
    }

    const batch = db.batch();
    let batchCount = 0;
    for (const doc of chunk) {
      const title = titles.get(doc.id);
      if (!title) {
        notFound++;
        continue;
      }
      batch.update(doc.ref, { label: title });
      batchCount++;
    }
    if (batchCount > 0) {
      await batch.commit();
      renamed += batchCount;
    }
    console.log(`Processed ${Math.min(i + 50, generic.length)}/${generic.length}`);
  }

  if (!dryRun) {
    console.log(`Renamed ${renamed} clips. ${notFound} had no title from YouTube (video removed/private) and were left as-is.`);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
