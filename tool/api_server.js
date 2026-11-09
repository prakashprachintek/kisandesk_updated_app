// Local HTTP wrapper around fetch_youtube_reels.js's runFetch(), so a run
// can be triggered with a request (e.g. curl, Postman, a button in an
// internal admin tool) instead of a terminal command.
//
// Usage:
//   node api_server.js [--port=4321]
//
// Reads the same credentials the CLI script does:
//   - Firebase service account key: ./serviceAccountKey.json (or set
//     GOOGLE_APPLICATION_CREDENTIALS)
//   - YouTube API key: YOUTUBE_API_KEY env var, or ./.youtube_key
//   - Admin key guarding this server: ADMIN_API_KEY env var, or
//     ./.admin_api_key (created on first run if missing) — required as
//     the `x-api-key` header on every request, since this endpoint writes
//     to the production `reels` collection and burns YouTube quota, so it
//     shouldn't be triggerable by anything else running on the machine.
//
// Endpoints (all require the x-api-key header described below):
//   GET  /health        -> { status: "ok" }, no auth required
//   GET  /reels-count    -> { count: <number> } — live count of the
//     `reels` collection, via a Firestore count() aggregation query.
//   POST /fetch-reels    -> runs the same fetch-and-write flow as the CLI.
//     Body (all optional, same meaning as the CLI flags):
//       { "query": "farming shorts,krishi shorts", "max": 25,
//         "knRatio": 0.8, "dryRun": false }
//     Returns the run's summary as JSON.

const fs = require('fs');
const path = require('path');
const express = require('express');
const { getFirestore } = require('firebase-admin/firestore');
const { runFetch, getFirebaseApp } = require('./fetch_youtube_reels');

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

function readOrCreateSecret(filePath, envValue) {
  if (envValue) return envValue;
  if (fs.existsSync(filePath)) return fs.readFileSync(filePath, 'utf8').trim();
  const generated = require('crypto').randomBytes(24).toString('hex');
  fs.writeFileSync(filePath, generated, 'utf8');
  console.log(`Generated a new admin key at ${filePath} — use it as the x-api-key header.`);
  return generated;
}

const args = parseArgs(process.argv.slice(2));
const port = parseInt(args.port || '4321', 10);

const youtubeKeyPath = path.join(__dirname, '.youtube_key');
const youtubeApiKey =
  process.env.YOUTUBE_API_KEY ||
  (fs.existsSync(youtubeKeyPath) ? fs.readFileSync(youtubeKeyPath, 'utf8').trim() : undefined);

const adminApiKey = readOrCreateSecret(
  path.join(__dirname, '.admin_api_key'),
  process.env.ADMIN_API_KEY
);

const firebaseKeyPath = path.join(__dirname, 'serviceAccountKey.json');

let isRunning = false;

function requireAuth(req, res, next) {
  if (req.get('x-api-key') !== adminApiKey) {
    return res.status(401).json({ error: 'Missing or invalid x-api-key header.' });
  }
  next();
}

const app = express();
app.use(express.json());

app.get('/health', (_req, res) => res.json({ status: 'ok' }));

app.get('/reels-count', requireAuth, async (_req, res) => {
  try {
    const db = getFirestore(getFirebaseApp(firebaseKeyPath));
    const snapshot = await db.collection('reels').count().get();
    res.json({ count: snapshot.data().count });
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: err.message });
  }
});

app.post('/fetch-reels', requireAuth, async (req, res) => {
  if (isRunning) {
    return res.status(409).json({ error: 'A fetch is already running — try again shortly.' });
  }
  if (!youtubeApiKey) {
    return res.status(500).json({
      error: 'Missing YouTube API key — set YOUTUBE_API_KEY or create tool/.youtube_key.',
    });
  }

  const body = req.body || {};
  isRunning = true;
  try {
    const summary = await runFetch({
      key: firebaseKeyPath,
      'youtube-key': youtubeApiKey,
      query: body.query,
      max: body.max !== undefined ? String(body.max) : undefined,
      'kn-ratio': body.knRatio !== undefined ? String(body.knRatio) : undefined,
      'dry-run': body.dryRun === true,
    });
    res.json(summary);
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: err.message });
  } finally {
    isRunning = false;
  }
});

app.listen(port, () => {
  console.log(`Reel-fetch API listening on http://localhost:${port}`);
  console.log(`POST /fetch-reels with header "x-api-key: ${adminApiKey}"`);
});
