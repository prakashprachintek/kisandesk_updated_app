// Audits the existing `reels` catalogue for agriculture relevance (see
// is_agriculture_relevant.js) and, with --apply=true, deletes the ones
// that don't match. Dry run by default — always look at the numbers (and
// ideally a sample of what would be removed) before running --apply=true,
// since keyword matching isn't perfect and can reject a genuinely
// agricultural video with an unusually generic title.
//
// Uses videos.list (1 unit/call for up to 50 ids) to re-fetch each
// video's description for a stronger relevance signal than the stored
// title alone — this is a separate, much cheaper quota bucket than
// search.list, so it can usually still run even on a day search.list is
// exhausted.
//
// Usage:
//   node audit_reel_relevance.js --key=serviceAccountKey.json --youtube-key=YOUR_YOUTUBE_API_KEY
//   node audit_reel_relevance.js --key=... --youtube-key=... --apply=true

const fs = require('fs');
const path = require('path');
const https = require('https');
const { initializeApp, cert } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { isAgricultureRelevant } = require('./is_agriculture_relevant');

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

async function fetchDescriptions(apiKey, ids) {
  const params = new URLSearchParams({
    part: 'snippet',
    id: ids.join(','),
    key: apiKey,
  });
  const data = await getJson(
    `https://www.googleapis.com/youtube/v3/videos?${params}`
  );
  const map = new Map();
  for (const item of data.items || []) {
    map.set(item.id, (item.snippet && item.snippet.description) || '');
  }
  return map;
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
  const apply = args.apply === 'true';

  const app = initializeApp({
    credential: cert(require(path.resolve(firebaseKeyPath))),
  });
  const db = getFirestore(app);
  const collection = db.collection('reels');

  const snapshot = await collection.get();
  console.log(`Total clips: ${snapshot.size}`);

  const offTopic = [];
  const docsById = new Map(snapshot.docs.map((d) => [d.id, d]));
  const allIds = [...docsById.keys()];

  for (let i = 0; i < allIds.length; i += 50) {
    const batch = allIds.slice(i, i + 50);
    let descriptions = new Map();
    try {
      descriptions = await fetchDescriptions(youtubeApiKey, batch);
    } catch (e) {
      console.error(`videos.list failed for batch starting at ${i}: ${e.message}`);
      console.error('Stopping here — re-run later once quota allows to cover the rest.');
      break;
    }
    for (const id of batch) {
      const doc = docsById.get(id);
      const title = doc.data().label || '';
      const description = descriptions.get(id) || '';
      if (!isAgricultureRelevant(title, description)) {
        offTopic.push({ id, title });
      }
    }
    console.log(`Checked ${Math.min(i + 50, allIds.length)}/${allIds.length}`);
  }

  console.log(`\nOff-topic (would remove): ${offTopic.length}/${allIds.length}`);
  console.log('Sample:');
  for (const clip of offTopic.slice(0, 30)) {
    console.log(`  ${clip.id}: ${clip.title}`);
  }
  if (offTopic.length > 30) console.log(`  ...and ${offTopic.length - 30} more`);

  const reportPath = path.join(__dirname, 'flagged_off_topic.json');
  fs.writeFileSync(reportPath, JSON.stringify(offTopic, null, 2));
  console.log(`\nFull list (${offTopic.length} clips) written to ${reportPath}`);

  if (!apply) {
    console.log('\nDry run — nothing deleted. Re-run with --apply=true to actually delete these.');
    return;
  }

  const BATCH_SIZE = 450;
  for (let i = 0; i < offTopic.length; i += BATCH_SIZE) {
    const chunk = offTopic.slice(i, i + BATCH_SIZE);
    const batch = db.batch();
    for (const clip of chunk) batch.delete(collection.doc(clip.id));
    await batch.commit();
  }
  console.log(`Deleted ${offTopic.length} off-topic clips.`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
