// Best-effort language tag for a reel, matching the app's 4 supported
// locales (en, hi, kn, mr — see assets/lang/*.json). Shared by
// fetch_youtube_reels.js (new clips) and backfill_reel_languages.js
// (existing clips that predate this field).
//
// YouTube's defaultAudioLanguage/defaultLanguage are the most reliable
// signal when present, but a lot of Shorts uploaders never set them, so
// this falls back to a Unicode-script heuristic on the title. Hindi and
// Marathi both use Devanagari script and can't be reliably told apart
// from script alone — those default to 'hi' as the more common of the
// two. This is a best-effort label for sorting/filtering, not a
// guarantee.

const SUPPORTED = new Set(['en', 'hi', 'kn', 'mr']);

function normalizeApiLanguageCode(code) {
  if (!code) return null;
  const base = code.toLowerCase().split('-')[0];
  return SUPPORTED.has(base) ? base : null;
}

function detectFromScript(title) {
  if (!title) return null;
  if (/[ಀ-೿]/.test(title)) return 'kn'; // Kannada script
  if (/[ऀ-ॿ]/.test(title)) return 'hi'; // Devanagari (hi or mr)
  return null;
}

function detectLanguage({ title, defaultAudioLanguage, defaultLanguage }) {
  return (
    normalizeApiLanguageCode(defaultAudioLanguage) ||
    normalizeApiLanguageCode(defaultLanguage) ||
    detectFromScript(title) ||
    'en'
  );
}

module.exports = { detectLanguage };
