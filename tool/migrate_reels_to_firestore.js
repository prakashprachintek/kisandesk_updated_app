// One-time migration: pushes the reel catalogue that used to be hardcoded
// in lib/src/shared/presentation/widgets/reel_widgets.dart into the
// `reels` Firestore collection, so the app can read it dynamically instead.
//
// Usage:
//   node migrate_reels_to_firestore.js --key=path/to/serviceAccountKey.json
//
// Get the service account key from: Firebase Console -> Project Settings
// -> Service Accounts -> Generate new private key. Keep it out of git (see
// .gitignore — tool/*serviceAccount*.json and tool/*.key.json are already
// excluded).
//
// Safe to re-run: documents are keyed by YouTube video ID, so re-running
// this just overwrites the same docs instead of duplicating them.

const fs = require('fs');
const path = require('path');
const { initializeApp, cert } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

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

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const keyPath = args.key || process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (!keyPath) {
    console.error(
      'Missing service account key. Pass --key=path/to/serviceAccountKey.json ' +
        'or set GOOGLE_APPLICATION_CREDENTIALS.'
    );
    process.exit(1);
  }

  const seedPath = args.seed || path.join(__dirname, '.reels_migration_seed.json');
  if (!fs.existsSync(seedPath)) {
    console.error(`Seed file not found: ${seedPath}`);
    process.exit(1);
  }
  const clips = JSON.parse(fs.readFileSync(seedPath, 'utf8'));
  console.log(`Loaded ${clips.length} clips from ${seedPath}`);

  const app = initializeApp({
    credential: cert(require(path.resolve(keyPath))),
  });
  const db = getFirestore(app);
  const collection = db.collection('reels');

  // Firestore batches cap out at 500 writes.
  const BATCH_SIZE = 450;
  let written = 0;
  for (let i = 0; i < clips.length; i += BATCH_SIZE) {
    const batch = db.batch();
    const chunk = clips.slice(i, i + BATCH_SIZE);
    for (const clip of chunk) {
      const ref = collection.doc(clip.id);
      batch.set(ref, {
        youtubeVideoId: clip.id,
        label: clip.label,
        addedAt: FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    written += chunk.length;
    console.log(`Committed ${written}/${clips.length}`);
  }

  console.log(`Done. ${written} clips written to the 'reels' collection.`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
