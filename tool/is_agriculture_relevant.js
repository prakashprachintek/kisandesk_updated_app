// Best-effort agriculture-relevance check on a video's title+description,
// used both to gate new fetches (fetch_youtube_reels.js) and to audit the
// existing catalogue (audit_reel_relevance.js). Search keywords alone
// (e.g. "farming shorts") pull in a lot of loosely-tagged content — rural
// lifestyle vlogs, devotional cow videos, trending songs with a #farming
// hashtag — that isn't actually about farming. This requires at least one
// real agriculture/farming term to show up in the text, across all 4 of
// the app's supported languages plus common romanized/mixed-script forms.
//
// This is keyword matching, not real NLP classification — it will still
// let through some borderline content and may occasionally reject a
// genuinely agricultural video with an unusually generic title. It's a
// meaningfully better filter than raw search-keyword trust alone, not a
// perfect one.

const KEYWORDS = [
  // English
  'farm', 'farmer', 'farming', 'agriculture', 'agri ', 'agri-', 'agricultural',
  'crop', 'harvest', 'cultivat', 'irrigation', 'fertilizer', 'pesticide',
  'tractor', 'plough', 'plow', 'soil', 'seed', 'sowing', 'dairy', 'cattle',
  'livestock', 'poultry', 'goat farm', 'sheep farm', 'horticulture', 'organic farming',
  'plantation', 'orchard', 'paddy', 'sugarcane', 'vegetable farming',
  'fruit farming', 'agronomy', 'kisan', 'krishi', 'farmland', 'greenhouse',
  'hydroponic', 'agritech', 'agri tech', 'rural farm', 'cow farm', 'buffalo farm',
  'grow ', 'growing', 'gardening', 'nursery', 'sapling', 'yield', 'rotavator',
  'harvester', 'sprinkler', 'drip irrigation', 'beekeeping', 'apiary', 'bee farm',
  'aquaculture', 'fish farming', 'sericulture', 'agroforestry', 'terrace farming',
  'natural farming', 'permaculture', 'compost', 'manure', 'weed', 'weeding',
  'brush cutter', 'fodder', 'napier', 'silage',
  // Common Indian crop/produce names, since titles often name just the crop
  // without an explicit "farming"/"agriculture" word.
  'onion', 'tomato', 'chilli', 'chili', 'potato', 'banana', 'mango', 'coconut',
  'arecanut', 'areca nut', 'betel nut', 'wheat', 'cotton crop', 'grape farming',
  'pomegranate', 'papaya', 'brinjal', 'cabbage', 'cauliflower', 'ginger farming',
  'turmeric farming', 'coffee plantation', 'tea plantation', 'jasmine farming',
  'marigold farming', 'groundnut', 'millet',

  // Kannada
  'ಕೃಷಿ', 'ರೈತ', 'ಬೆಳೆ', 'ಹೊಲ', 'ತೋಟ', 'ತೋಟಗಾರಿಕೆ', 'ಸಾವಯವ', 'ಹೈನುಗಾರಿಕೆ',
  'ಜಾನುವಾರು', 'ಕುರಿ', 'ಮೇಕೆ', 'ಹಸು', 'ಎಮ್ಮೆ', 'ಕೋಳಿ', 'ನಾಟಿ', 'ಗೊಬ್ಬರ',
  'ನೀರಾವರಿ', 'ಬಿತ್ತನೆ', 'ಕೊಯ್ಲು', 'ಟ್ರ್ಯಾಕ್ಟರ್', 'ಕೃಷಿಕ', 'ಬೀಜ', 'ತರಕಾರಿ',
  'ಕಬ್ಬು', 'ಭತ್ತ', 'ಉಳುಮೆ', 'ರೈತರ', 'ಈರುಳ್ಳಿ', 'ಟೊಮೇಟೊ', 'ಮೆಣಸಿನಕಾಯಿ',
  'ಅಡಿಕೆ', 'ಬಾಳೆ', 'ಮಾವು', 'ತೆಂಗು', 'ಕಳೆ', 'ಮೇವು', 'ಜೇನು',

  // Hindi
  'कृषि', 'किसान', 'खेत', 'खेती', 'फसल', 'बुवाई', 'कटाई', 'सिंचाई', 'उर्वरक',
  'खाद', 'जैविक', 'बागवानी', 'डेयरी', 'पशुपालन', 'मुर्गी पालन', 'बकरी',
  'भेड़', 'गाय', 'भैंस', 'ट्रैक्टर', 'बीज', 'सब्जी', 'गन्ना', 'धान', 'प्याज',
  'टमाटर', 'चारा', 'खरपतवार',
  // Common romanized/Hinglish farming words — titles frequently mix Latin
  // script with Hindi, so Devanagari-only matching misses these.
  'kheti', 'khet ', 'kisan', 'fasal', 'jugad', 'ugane', 'ugana',

  // Marathi
  'शेती', 'शेतकरी', 'शेत', 'पीक', 'पेरणी', 'कापणी', 'सिंचन', 'सेंद्रिय',
  'फळबाग', 'दुग्ध', 'पशुपालन', 'कुक्कुटपालन', 'शेळी', 'मेंढी', 'म्हैस',
  'ट्रॅक्टर', 'बियाणे', 'भाजी', 'ऊस', 'भात', 'कांदा', 'गवत',
];

function isAgricultureRelevant(title, description) {
  const text = `${title || ''} ${description || ''}`.toLowerCase();
  return KEYWORDS.some((kw) => text.includes(kw.toLowerCase()));
}

module.exports = { isAgricultureRelevant, KEYWORDS };
