// Ferrum শেখার পাতা — সব পাঠ এখানে রাখা আছে।
// নতুন ফিচার এলে: নিচের lessons-এ নতুন পাঠ যোগ করো (বা পুরোনো পাঠ ঠিক করো)
// আর updates-এর একদম উপরে সহজ বাংলায় খবরটা লিখে দাও। প্রতি কমিটেই!
// ডিজাইন নিয়ম: কোথাও ইমোজি নয় — শুধু SVG আইকন (নিচের ICONS)।

const ICONS = {
  cpu: '<rect x="6" y="6" width="12" height="12" rx="2"/><rect x="10" y="10" width="4" height="4"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/>',
  box: '<path d="M21 8l-9-5-9 5v8l9 5 9-5z"/><path d="M3 8l9 5 9-5M12 13v8"/>',
  pencil: '<path d="M17 3a2.8 2.8 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5z"/>',
  branch: '<circle cx="6" cy="6" r="3"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="6" r="3"/><path d="M6 9v6M18 9a9 9 0 0 1-9 9"/>',
  repeat: '<path d="M17 2l4 4-4 4"/><path d="M3 11v-1a4 4 0 0 1 4-4h14M7 22l-4-4 4-4"/><path d="M21 13v1a4 4 0 0 1-4 4H3"/>',
  puzzle: '<path d="M10 3a2 2 0 1 1 4 0v2h7v7h-2a2 2 0 1 0 0 4h2v5H9v-2a2 2 0 1 0-4 0H3V9h5V7a2 2 0 1 1 2-2z" transform="scale(0.92) translate(1 1)"/>',
  layers: '<path d="M12 2l10 6-10 6L2 8z"/><path d="M2 14l10 6 10-6"/>',
  book: '<path d="M2 4h6a4 4 0 0 1 4 4v13a3 3 0 0 0-3-3H2z"/><path d="M22 4h-6a4 4 0 0 0-4 4v13a3 3 0 0 1 3-3h7z"/>',
  window: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 9h18M7 6.5h.01M10 6.5h.01"/>',
  shield: '<path d="M12 22s8-3.6 8-10V5l-8-3-8 3v7c0 6.4 8 10 8 10z"/><path d="M9 12l2 2 4-4"/>',
  alert: '<path d="M12 3L2 20h20z"/><path d="M12 10v4M12 17.5h.01"/>',
  bell: '<path d="M18 8a6 6 0 1 0-12 0c0 7-3 8-3 8h18s-3-1-3-8"/><path d="M10.3 21a2 2 0 0 0 3.4 0"/>',
  hammer: '<path d="M14 5l5 5M11 8l5-5 3 3-5 5zM11 8L3 16l5 5 8-8"/>',
  backpack: '<path d="M6 21V9a6 6 0 0 1 12 0v12z"/><path d="M6 21h12M9 21v-6h6v6M9 9a3 3 0 0 1 6 0"/>',
  dice: '<rect x="3" y="3" width="18" height="18" rx="4"/><circle cx="8.5" cy="8.5" r="1.3" fill="currentColor" stroke="none"/><circle cx="15.5" cy="15.5" r="1.3" fill="currentColor" stroke="none"/><circle cx="15.5" cy="8.5" r="1.3" fill="currentColor" stroke="none"/><circle cx="8.5" cy="15.5" r="1.3" fill="currentColor" stroke="none"/>',
  flask: '<path d="M10 2v6L4.5 18a2 2 0 0 0 1.8 3h11.4a2 2 0 0 0 1.8-3L14 8V2"/><path d="M8.5 2h7M7 15h10"/>',
  map: '<path d="M9 4L3 6v14l6-2 6 2 6-2V4l-6 2-6-2z"/><path d="M9 4v14M15 6v14"/>',
  check: '<path d="M20 6L9 17l-5-5"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/>',
  code: '<path d="M8 6l-6 6 6 6M16 6l6 6-6 6"/>',
  copy: '<rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/>',
  list: '<path d="M8 6h13M8 12h13M8 18h13M3.5 6h.01M3.5 12h.01M3.5 18h.01"/>',
  star: '<path d="M12 2l3.1 6.3 6.9 1-5 4.9 1.2 6.8L12 17.8 5.8 21 7 14.2 2 9.3l6.9-1z"/>',
  target: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/>',
  help: '<circle cx="12" cy="12" r="9"/><path d="M9.1 9a3 3 0 0 1 5.8 1c0 2-3 2.6-3 4M12 17.5h.01"/>',
  arrowLeft: '<path d="M19 12H5M12 19l-7-7 7-7"/>',
  arrowRight: '<path d="M5 12h14M12 5l7 7-7 7"/>',
  sparkle: '<path d="M12 3l1.9 5.6L19.5 10l-5.6 1.9L12 17.5l-1.9-5.6L4.5 10l5.6-1.4z"/><path d="M19 15l.8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8z"/>',
  lightbulb: '<path d="M9 18h6M10 21h4"/><path d="M12 3a6 6 0 0 0-4 10.5c.8.7 1 1.5 1 2.5h6c0-1 .2-1.8 1-2.5A6 6 0 0 0 12 3z"/>',
};

function icon(name, cls) {
  return `<svg class="icon ${cls || ""}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[name] || ""}</svg>`;
}

const lessons = [
  {
    id: "computer",
    icon: "cpu",
    title: "কম্পিউটার আর প্রোগ্রাম কী?",
    subtitle: "শুরুটা এখান থেকে",
    story: "কম্পিউটার হলো খুব বাধ্য একটা রোবট। সে নিজে নিজে কিছু ভাবে না। তুমি যা বলবে, ঠিক তাই করবে — খুব তাড়াতাড়ি, একদম ভুল না করে। কিন্তু রোবটটা মানুষের ভাষা বোঝে না। তাই দরকার একটা ভাষা, যেটা দিয়ে তুমি ওকে কাজ বলতে পারো। Ferrum হলো সেই ভাষাগুলোর একটা।",
    what: [
      "প্রোগ্রাম মানে রোবটের জন্য লেখা কাজের তালিকা।",
      "কম্পাইলার (compiler) হলো অনুবাদক: সে তোমার Ferrum কোড পড়ে কম্পিউটারের নিজের ভাষায় বদলে দেয়।",
      "Ferrum-এর অনুবাদকের নাম ferroc। মজার ব্যাপার: ferroc নিজে লেখা হয়েছে assembly নামের খুব নিচের স্তরের ভাষায় — মানে রোবটের কানের একদম কাছের ভাষায়!",
      "অনুবাদ শেষ হলে তৈরি হয় আসল প্রোগ্রাম (binary), যেটা সরাসরি চলে। কোনো মাঝখানের সাহায্যকারী লাগে না।",
    ],
    code: "fn main() -> i64 {\n    return 42;\n}",
    lines: [
      "fn main() — প্রোগ্রাম এখান থেকে শুরু হয়। main মানে প্রধান দরজা।",
      "-> i64 — এই কাজটা শেষে একটা বড় পূর্ণসংখ্যা উত্তর দেবে।",
      "return 42; — উত্তর হলো 42। প্রোগ্রাম শেষ, উত্তর পৌঁছে গেল।",
    ],
    remember: "তুমি লেখো Ferrum → ferroc অনুবাদ করে → কম্পিউটার চালায়। এই তিন ধাপই সব প্রোগ্রামিংয়ের গোড়ার কথা।",
    tryIt: "42 বদলে নিজের বয়স লিখে দেখো। উত্তরও বদলে যাবে!",
    quiz: {
      q: "কম্পাইলারের কাজ কী?",
      options: ["গান বাজানো", "কোড অনুবাদ করে কম্পিউটারের ভাষায় বদলানো", "ছবি আঁকা"],
      answer: 1,
      explain: "ঠিক! কম্পাইলার হলো অনুবাদক। Ferrum-এর অনুবাদকের নাম ferroc।",
    },
  },
  {
    id: "box",
    icon: "box",
    title: "let — নাম দেওয়া বাক্স",
    subtitle: "সংখ্যা রেখে দেওয়া",
    story: "মনে করো তোমার কাছে একটা বাক্স আছে। বাক্সের গায়ে নাম লিখে দিলে — যেমন ‘আপেল’। তারপর বাক্সে ১০টা আপেল রাখলে। পরে ‘আপেল’ বললেই বোঝা যাবে কোন বাক্সের কথা হচ্ছে। প্রোগ্রামে এই বাক্স বানানোর শব্দ হলো let।",
    what: [
      "let x: i64 = 10; মানে: x নামের বাক্স বানাও, তাতে 10 রাখো।",
      "i64 মানে বাক্সে বড় পূর্ণসংখ্যা থাকবে (ঋণাত্মকও হতে পারে)।",
      "একবার বাক্স বানালে তার নাম দিয়েই সংখ্যাটা ব্যবহার করা যায়।",
      "সাধারণ let বাক্সের জিনিস বদলানো যায় না। এটা নিরাপত্তার জন্য — ভুল করে কেউ বদলে ফেলতে পারবে না।",
    ],
    code: "fn main() -> i64 {\n    let x: i64 = 10;\n    let y: i64 = 32;\n    return x + y;\n}",
    lines: [
      "x বাক্সে 10, y বাক্সে 32।",
      "x + y মানে দুই বাক্সের সংখ্যা যোগ করো: 10 + 32 = 42।",
      "return সেই যোগফলটাই উত্তর হিসেবে পাঠায়।",
    ],
    remember: "let = নাম দেওয়া বাক্স। নাম ধরে ডাকলেই ভেতরের সংখ্যা পাওয়া যায়।",
    tryIt: "x আর y-তে অন্য সংখ্যা রেখে যোগফল 100 বানাও তো!",
    quiz: {
      q: "let x: i64 = 10; লিখলে কী হয়?",
      options: ["x নামের বাক্সে 10 রাখা হয়", "10 বার লুপ চলে", "কম্পিউটার বন্ধ হয়"],
      answer: 0,
      explain: "হ্যাঁ! x নামের বাক্স তৈরি হলো, ভেতরে রইল 10।",
    },
  },
  {
    id: "mut",
    icon: "pencil",
    title: "let mut — বদলানো যায় এমন বাক্স",
    subtitle: "mut মানে বদলানো যাবে",
    story: "কিছু বাক্সে তালা দেওয়া থাকে (সাধারণ let)। আবার কিছু বাক্স খোলা রাখতে হয়, কারণ ভেতরের জিনিস বারবার বদলাতে হবে — যেমন খেলার স্কোর। বাক্স খোলা রাখতে চাইলে লিখতে হয় let mut। mut এসেছে mutable থেকে, মানে ‘বদলানো যায়’।",
    what: [
      "let mut score: i64 = 0; — score বাক্স বদলানো যাবে।",
      "score = 5; — বাক্সে নতুন সংখ্যা রাখো।",
      "score += 1; — আগের সংখ্যার সঙ্গে 1 যোগ করে আবার রাখো। এটা score = score + 1-এর ছোট রূপ।",
      "তালা দেওয়া বাক্স (let) বদলাতে গেলে ferroc থামিয়ে বলবে: এটা বদলানো যাবে না! ভুল ধরার এই অভ্যাসটাই Ferrum-কে নিরাপদ করে।",
    ],
    code: "fn main() -> i64 {\n    let mut score: i64 = 40;\n    score += 2;\n    return score;\n}",
    lines: [
      "score শুরুতে 40।",
      "score += 2 মানে 40 + 2 = 42, সেটাই আবার score-এ রাখা হলো।",
      "উত্তর 42।",
    ],
    remember: "বদলাতে চাইলে mut লিখতেই হবে। না লিখলে বাক্সে তালা — ভুল করে বদলানো যাবে না।",
    tryIt: "score থেকে 8 বিয়োগ করে 34 বানাও। ইঙ্গিত: -= ব্যবহার করো।",
    quiz: {
      q: "কোন বাক্সের সংখ্যা বদলানো যায়?",
      options: ["let x", "let mut x", "দুটোই"],
      answer: 1,
      explain: "শুধু let mut বাক্স বদলানো যায়। সাধারণ let-এ তালা দেওয়া থাকে।",
    },
  },
  {
    id: "if",
    icon: "branch",
    title: "if / else — সিদ্ধান্ত নেওয়া",
    subtitle: "যদি… তাহলে… নাহলে…",
    story: "তুমি প্রতিদিন সিদ্ধান্ত নাও: ‘যদি বৃষ্টি হয়, তাহলে ছাতা নেব; নাহলে নেব না।’ প্রোগ্রামেও এমন সিদ্ধান্ত লাগে। if মানে ‘যদি’, else মানে ‘নাহলে’।",
    what: [
      "if শর্ত { ... } — শর্ত সত্যি হলে ভেতরের কাজ হবে।",
      "else { ... } — শর্ত মিথ্যা হলে এই কাজ হবে।",
      "else if দিয়ে অনেকগুলো সিদ্ধান্ত একে একে পরীক্ষা করা যায়।",
      "শর্তে তুলনা করা যায়: < (ছোট), > (বড়), == (সমান), != (সমান নয়)।",
      "true মানে সত্যি, false মানে মিথ্যা। && মানে ‘এবং’, || মানে ‘অথবা’।",
    ],
    code: "fn main() -> i64 {\n    let rain: i64 = 1;\n    if rain == 1 {\n        return 42;\n    } else {\n        return 7;\n    }\n}",
    lines: [
      "rain-এর মান 1, মানে বৃষ্টি হচ্ছে।",
      "শর্ত rain == 1 সত্যি, তাই উত্তর 42।",
      "rain যদি 0 হতো, উত্তর হতো 7।",
    ],
    remember: "if = যদি, else = নাহলে। কম্পিউটার শর্ত দেখে কোন রাস্তায় যাবে ঠিক করে।",
    tryIt: "rain-এর মান 0 করে দেখো উত্তর বদলায় কিনা।",
    quiz: {
      q: "else কখন চলে?",
      options: ["সবসময়", "if-এর শর্ত মিথ্যা হলে", "কখনোই না"],
      answer: 1,
      explain: "if-এর শর্ত মিথ্যা হলেই else-এর কাজ চলে।",
    },
  },
  {
    id: "loop",
    icon: "repeat",
    title: "while আর loop — একই কাজ বারবার",
    subtitle: "পুনরাবৃত্তি",
    story: "মনে করো তোমাকে ১ থেকে ৪২ পর্যন্ত গুনতে হবে। একই কাজ বারবার হাতে লেখা বোকামি। লুপ (loop) মানে: একই কাজ ঘুরে ঘুরে করো, যতক্ষণ না থামার সময় হয়। যেমন মাঠে দৌড়ের চক্কর।",
    what: [
      "while শর্ত { ... } — শর্ত সত্যি থাকা পর্যন্ত ভেতরের কাজ বারবার হবে।",
      "loop { ... } — থামার কথা না বললে চলতেই থাকবে।",
      "break মানে লুপ থেকে বেরিয়ে যাও। continue মানে এই চক্কর বাদ দিয়ে পরের চক্করে যাও।",
      "সাবধান: শর্ত কখনো মিথ্যা না হলে লুপ চিরকাল ঘুরবে! তাই ভেতরে কিছু একটা বদলাতে হয়।",
    ],
    code: "fn main() -> i64 {\n    let mut n: i64 = 0;\n    while n < 42 {\n        n += 1;\n    }\n    return n;\n}",
    lines: [
      "n শুরুতে 0।",
      "n যতক্ষণ 42-এর ছোট, ততক্ষণ 1 করে বাড়াও।",
      "n যখন 42 হলো, শর্ত মিথ্যা — লুপ থামল। উত্তর 42।",
    ],
    remember: "লুপ = একই কাজ বারবার। থামার শর্ত ঠিক রাখা সবচেয়ে জরুরি।",
    tryIt: "2 করে বাড়িয়ে 42-তে পৌঁছাতে কয় চক্কর লাগবে, ভেবে দেখো।",
    quiz: {
      q: "break কী করে?",
      options: ["লুপ আরও জোরে চালায়", "লুপ থেকে বেরিয়ে যায়", "কম্পিউটার ভাঙে"],
      answer: 1,
      explain: "break মানে লুপ ছেড়ে বেরিয়ে যাওয়া।",
    },
  },
  {
    id: "function",
    icon: "puzzle",
    title: "fn — সাহায্যকারী বন্ধু (ফাংশন)",
    subtitle: "কাজ ভাগ করে দেওয়া",
    story: "বড় কাজ একা করা কঠিন। তুমি বন্ধুদের ছোট ছোট কাজ ভাগ করে দাও: ‘তুই যোগ কর, তুই গুণ কর।’ প্রোগ্রামে এই সাহায্যকারী বন্ধুর নাম ফাংশন (function)। fn দিয়ে নতুন বন্ধু বানানো হয়।",
    what: [
      "fn add(a: i64, b: i64) -> i64 — add নামের বন্ধু, সে দুটো সংখ্যা নেয়, একটা সংখ্যা ফেরত দেয়।",
      "বন্ধুকে ডাকতে নাম লিখে বন্ধনীতে সংখ্যা দিতে হয়: add(20, 22)।",
      "একই বন্ধুকে বারবার ডাকা যায়। বন্ধু নিজেকেও ডাকতে পারে — একে বলে recursion, যেমন আয়নার সামনে আয়না!",
      "ferroc সব বন্ধুর নাম আগেই জেনে নেয়, তাই ভুল নামে ডাকলে বা ভুল সংখ্যক জিনিস দিলে সে আগেই থামিয়ে দেয়।",
    ],
    code: "fn add(a: i64, b: i64) -> i64 {\n    return a + b;\n}\n\nfn main() -> i64 {\n    return add(20, 22);\n}",
    lines: [
      "add বন্ধু দুটো সংখ্যা যোগ করে ফেরত দেয়।",
      "main থেকে add(20, 22) ডাকা হলো।",
      "20 + 22 = 42, সেটাই উত্তর।",
    ],
    remember: "ফাংশন = নাম দেওয়া ছোট কাজ, যাকে বারবার ডাকা যায়।",
    tryIt: "multiply নামে গুণ করার বন্ধু বানিয়ে 6 × 7 = 42 করো।",
    quiz: {
      q: "add(20, 22) লিখলে কী হয়?",
      options: ["add বন্ধুকে 20 আর 22 দিয়ে ডাকা হয়", "নতুন বাক্স তৈরি হয়", "লুপ চলে"],
      answer: 0,
      explain: "নাম আর বন্ধনী মানেই বন্ধুকে ডাকা হচ্ছে।",
    },
  },
  {
    id: "array",
    icon: "layers",
    title: "অ্যারে [i64; N] — সারি বাঁধা তাক",
    subtitle: "অনেক সংখ্যা একসঙ্গে",
    story: "একটা বাক্সে একটা সংখ্যা থাকে। কিন্তু যদি অনেক সংখ্যা রাখতে হয়? তখন লাগে তাকওয়ালা আলমারি — সারি বাঁধা অনেকগুলো খোপ। প্রোগ্রামে এর নাম অ্যারে (array)। প্রতিটা খোপের নম্বর আছে, গোনা শুরু হয় 0 থেকে!",
    what: [
      "let a: [i64; 3] = [10, 20, 12]; — 3 খোপের আলমারি, খোপে খোপে সংখ্যা।",
      "a[0] মানে প্রথম খোপ (10), a[1] দ্বিতীয় (20), a[2] তৃতীয় (12)।",
      "a.len() বললে জানা যায় কয়টা খোপ আছে।",
      "পাহারাদার: a[5] বলে নেই এমন খোপ খুলতে গেলে Ferrum থামিয়ে দেবে (panic)। অন্যের ঘরে ঢুকে পড়ার চেয়ে থেমে যাওয়া ভালো — এটাই নিরাপত্তা।",
      "[0; 4] লিখলে 4টা খোপেই 0 বসে যাবে।",
    ],
    code: "fn main() -> i64 {\n    let a: [i64; 3] = [10, 20, 12];\n    return a[0] + a[1] + a[2];\n}",
    lines: [
      "তিন খোপে 10, 20, 12।",
      "10 + 20 + 12 = 42।",
      "খোপের নম্বর 0 থেকে শুরু — এটা ভুললেই বিপদ!",
    ],
    remember: "অ্যারে = নম্বর দেওয়া খোপের সারি। নেই এমন খোপ খুলতে গেলে পাহারাদার থামিয়ে দেয়।",
    tryIt: "4 খোপের অ্যারে বানিয়ে যোগফল 42 করো।",
    quiz: {
      q: "a = [10, 20, 12] হলে a[1] কত?",
      options: ["10", "20", "12"],
      answer: 1,
      explain: "গোনা শুরু 0 থেকে: a[0]=10, a[1]=20, a[2]=12।",
    },
  },
  {
    id: "reference",
    icon: "book",
    title: "রেফারেন্স & — বই ধার দেওয়া",
    subtitle: "কপি না করে দেখতে দেওয়া",
    story: "তোমার কাছে একটা গল্পের বই আছে। বন্ধু পড়তে চাইলে তুমি পুরো বই ফটোকপি করে দাও না — বইটা ধার দাও। বন্ধু পড়ে ফেরত দেয়। Ferrum-এ ধার দেওয়ার চিহ্ন হলো &। যাকে ধার দেওয়া হলো, সে আসল জিনিসটাই দেখে, কপি নয়।",
    what: [
      "let r: &i64 = &x; — x-কে ধার দিলে, r দিয়ে x-কে দেখা যাবে।",
      "*r মানে ধার নেওয়া জিনিসটা খুলে দেখা (dereference)।",
      "&i64 ধার নিলে শুধু পড়া যায়, বদলানো যায় না।",
      "&mut i64 ধার নিলে বদলানোও যায় — কিন্তু তখন একবারে মাত্র একজনই ধার নিতে পারবে।",
      "কেন এই নিয়ম? দুজন একসঙ্গে একই খাতায় লিখলে গণ্ডগোল হবে। একজন লিখলে বাকিরা অপেক্ষা করবে — এটাই নিরাপত্তা।",
    ],
    code: "fn main() -> i64 {\n    let mut x: i64 = 40;\n    {\n        let m: &mut i64 = &mut x;\n        *m += 2;\n    }\n    return x;\n}",
    lines: [
      "x-কে বদলানোর ধার (&mut) দেওয়া হলো m-কে।",
      "*m += 2 মানে আসল x-এর সঙ্গেই 2 যোগ হলো।",
      "ধার শেষ (বন্ধনী বন্ধ), এখন x পড়া যাবে: 42।",
    ],
    remember: "& = ধার দেওয়া। পড়ার ধার অনেকজন নিতে পারে, লেখার ধার মাত্র একজন।",
    tryIt: "&i64 দিয়ে শুধু পড়ার ধার নিয়ে *r দিয়ে উত্তর দাও।",
    quiz: {
      q: "&mut ধার একসঙ্গে কয়জন নিতে পারে?",
      options: ["অনেকজন", "মাত্র একজন", "কেউ না"],
      answer: 1,
      explain: "লেখার ধার একবারে একজনেরই। নাহলে দুজন একসঙ্গে লিখে গণ্ডগোল করবে।",
    },
  },
  {
    id: "slice",
    icon: "window",
    title: "স্লাইস &[i64] — জানালা দিয়ে দেখা",
    subtitle: "অ্যারের একটা অংশ",
    story: "আলমারির সব খোপ না দেখিয়ে যদি শুধু মাঝের কয়েকটা খোপ দেখাতে চাও? তখন জানালা খুলে দাও — জানালা দিয়ে ওই অংশটাই দেখা যাবে। Ferrum-এ এই জানালার নাম স্লাইস (slice): &[i64]।",
    what: [
      "&a মানে পুরো অ্যারের জানালা। &a[1..3] মানে 1 নম্বর খোপ থেকে 3-এর আগ পর্যন্ত (1 আর 2 নম্বর খোপ)।",
      "&a[1..] মানে 1 থেকে শেষ পর্যন্ত। &a[..2] মানে শুরু থেকে 2-এর আগ পর্যন্ত।",
      "স্লাইসের ভেতরে দুটো জিনিস থাকে: কোথা থেকে শুরু (ঠিকানা) আর কয়টা খোপ (দৈর্ঘ্য)। তাই একে বলে fat pointer — মোটা পয়েন্টার!",
      "স্লাইস দিয়েই অ্যারে ফাংশনের কাছে পাঠানো যায় — পুরো আলমারি তুলে নেওয়ার দরকার নেই, জানালাটাই যথেষ্ট।",
      "জানালার বাইরে হাত বাড়ালেও পাহারাদার থামিয়ে দেয় (bounds check)।",
    ],
    code: "fn sum(s: &[i64]) -> i64 {\n    let mut total: i64 = 0;\n    let mut i: i64 = 0;\n    while i < s.len() {\n        total += s[i];\n        i += 1;\n    }\n    return total;\n}\n\nfn main() -> i64 {\n    let a: [i64; 4] = [10, 20, 5, 7];\n    return sum(&a);\n}",
    lines: [
      "sum বন্ধু অ্যারে নেয় না, নেয় জানালা (স্লাইস)।",
      "জানালা দিয়ে প্রতিটা খোপ পড়ে যোগ করে।",
      "10 + 20 + 5 + 7 = 42।",
    ],
    remember: "স্লাইস = অ্যারের জানালা। শুরু কোথায় + কয়টা খোপ — এই দুই তথ্যই যথেষ্ট।",
    tryIt: "&a[1..3] পাঠিয়ে মাঝের দুটো সংখ্যার যোগ বের করো।",
    quiz: {
      q: "&a[1..3] দিয়ে কোন খোপগুলো দেখা যাবে?",
      options: ["1, 2 আর 3", "1 আর 2", "শুধু 3"],
      answer: 1,
      explain: "শেষের নম্বরটা বাদ: 1 থেকে শুরু, 3-এর আগে থামো। তাই 1 আর 2।",
    },
  },
  {
    id: "borrow-checker",
    icon: "shield",
    title: "Borrow checker — ট্রাফিক পুলিশ",
    subtitle: "ধারের নিয়ম পাহারা দেয়",
    story: "রাস্তায় ট্রাফিক পুলিশ না থাকলে সবাই একসঙ্গে ঢুকে জ্যাম বাধাবে। Ferrum-এর ভেতরে একজন পুলিশ আছে — borrow checker। সে দেখে: ধার দেওয়ার নিয়ম কেউ ভাঙছে কিনা। নিয়ম ভাঙলে প্রোগ্রাম চলার আগেই সে থামিয়ে দেয়।",
    what: [
      "নিয়ম ১: পড়ার ধার (&) অনেকজন একসঙ্গে নিতে পারে।",
      "নিয়ম ২: লেখার ধার (&mut) একবারে মাত্র একজন। লেখার ধার চললে মালিক নিজেও পড়তে/লিখতে পারবে না।",
      "নিয়ম ৩: ধার চলা অবস্থায় মালিক জিনিসটা বদলাতে পারবে না।",
      "নিয়ম ৪: &mut ধার অন্যের হাতে দিয়ে দিলে (move) আগের জন আর ব্যবহার করতে পারবে না।",
      "ধার শেষ হয় তার এলাকা (scope) শেষ হলে — বন্ধনী বন্ধ মানেই ধার ফেরত।",
      "এখনকার পুলিশ একটু কড়া: ধার শেষ ব্যবহারের পরও এলাকা শেষ না হওয়া পর্যন্ত অপেক্ষা করে। পরে সে আরও বুদ্ধিমান হবে।",
    ],
    code: "fn main() -> i64 {\n    let mut x: i64 = 1;\n    let r: &i64 = &x;\n    x = 42;\n    return *r;\n}",
    lines: [
      "এই প্রোগ্রাম চলবে না! r পড়ার ধার নিয়ে আছে।",
      "এর মধ্যে x বদলাতে গেলে পুলিশ বলবে: borrow conflict!",
      "ঠিক করতে হলে ধারটা ছোট এলাকায় রাখতে হবে, তারপর বদলাতে হবে।",
    ],
    remember: "Borrow checker প্রোগ্রাম চলার আগেই ধারের গণ্ডগোল ধরে ফেলে। ভুল আগেভাগে ধরা পড়াই নিরাপত্তা।",
    tryIt: "উপরের ভুল প্রোগ্রামটা বন্ধনী দিয়ে ঠিক করে 42 বানাও।",
    quiz: {
      q: "পড়ার ধার চলা অবস্থায় মালিক বদলাতে গেলে কী হবে?",
      options: ["কিছুই না", "borrow checker থামিয়ে দেবে", "কম্পিউটার গরম হবে"],
      answer: 1,
      explain: "পুলিশ থামিয়ে দেবে — প্রোগ্রাম চলার আগেই ভুল ধরা পড়বে।",
    },
  },
  {
    id: "unsafe",
    icon: "alert",
    title: "unsafe আর raw pointer — বিপজ্জনক দরজা",
    subtitle: "বড়দের কাজ, সাবধানে",
    story: "বাড়িতে কিছু জায়গা থাকে যেখানে বাচ্চাদের যাওয়া নিষেধ — যেমন বিদ্যুতের মেইন সুইচ। কিন্তু মিস্ত্রির সেখানে যেতেই হয়। Ferrum-এ এমন জায়গার নাম unsafe। দরজায় বড় করে লেখা থাকে: ‘এখানে আমি নিজে দায়িত্ব নিচ্ছি।’",
    what: [
      "raw pointer (*i64 / *mut i64) হলো ঠিকানা লেখা কাগজ। কাগজে বাড়ির ঠিকানা আছে, কিন্তু বাড়িটা সত্যিই আছে কিনা কেউ গ্যারান্টি দেয় না!",
      "&raw mut x লিখলে x-এর ঠিকানার কাগজ পাওয়া যায়। কাগজ বানানো নিরাপদ, কিন্তু কাগজ দেখে বাড়িতে ঢোকা (*p) শুধু unsafe-এর ভেতরে করা যায়।",
      "ঠিকানা থেকে সরাসরি কাগজ বানাতে হয় এভাবে: 0x1000 as *mut i64 — এটাও শুধু unsafe-এ। 0x দিয়ে লেখা সংখ্যাকে বলে hex, ঠিকানা লিখতে এটাই ব্যবহার হয়।",
      "p.add(1) মানে পরের খোপের ঠিকানা। এটাও unsafe, কারণ ভুল দিকে হাঁটলে অন্যের বাড়িতে পৌঁছে যাবে!",
      "unsafe মানে ‘আমি জানি আমি কী করছি’ — পুলিশ তখন চোখ বন্ধ রাখে, দায়িত্ব তোমার। তাই unsafe যত ছোট রাখা যায়, তত ভালো।",
    ],
    code: "fn main() -> i64 {\n    let mut x: i64 = 40;\n    let p: *mut i64 = &raw mut x;\n    unsafe {\n        *p += 2;\n    }\n    return x;\n}",
    lines: [
      "p হলো x-এর ঠিকানা লেখা কাগজ।",
      "unsafe-এর ভেতরে *p দিয়ে আসল x-এ 2 যোগ হলো।",
      "unsafe ছাড়া *p লিখলে ferroc থামিয়ে দেবে।",
    ],
    remember: "raw pointer = ঠিকানার কাগজ। কাগজ দেখে ঢোকা শুধু unsafe-এ, নিজের দায়িত্বে।",
    warning: "ভুল ঠিকানায় ঢুকলে প্রোগ্রাম ধপ করে পড়ে যাবে (crash)। তাই unsafe শুধু তখনই, যখন সত্যিই দরকার — যেমন হার্ডওয়্যারের সঙ্গে কথা বলতে।",
    tryIt: "unsafe বাদ দিয়ে চালিয়ে দেখো ferroc কী বলে।",
    quiz: {
      q: "*p দিয়ে raw pointer-এর বাড়িতে ঢোকা কোথায় করা যায়?",
      options: ["যেকোনো জায়গায়", "শুধু unsafe-এর ভেতরে", "কোথাও না"],
      answer: 1,
      explain: "শুধু unsafe-এর ভেতরে। দরজায় লেখা থাকে: দায়িত্ব তোমার।",
    },
  },
  {
    id: "mmio",
    icon: "bell",
    title: "MMIO — হার্ডওয়্যারের দরজায় ঘণ্টা",
    subtitle: "volatile_read / volatile_write",
    story: "কম্পিউটারের ভেতরে অনেক যন্ত্র থাকে — পর্দা, কিবোর্ড, বাতি। প্রতিটা যন্ত্রের একটা করে বিশেষ ঠিকানা আছে। সেই ঠিকানায় সংখ্যা লিখলেই যন্ত্র কাজ করে — যেমন দরজার ঘণ্টা বাজানো। এই কায়দার নাম MMIO (memory-mapped I/O)।",
    what: [
      "volatile_write(p, 42) মানে: p ঠিকানায় এখনই 42 লিখে দাও। ‘এখনই’ কথাটা জরুরি — ঘণ্টা পরে বাজালে চলবে না!",
      "volatile_read(p) মানে: ওই ঠিকানা থেকে এখনই পড়ো। যন্ত্র নিজে থেকে মান বদলাতে পারে, তাই পুরোনো মনে রাখা মান চলবে না।",
      "দুটোই শুধু unsafe-এর ভেতরে করা যায়, কারণ ভুল ঠিকানায় ঘণ্টা বাজালে কী হবে কেউ জানে না।",
      "get_unchecked(i) হলো পাহারাদার ছাড়া খোপ খোলা — দ্রুত, কিন্তু ভুল নম্বর দিলে বিপদ। এটাও unsafe।",
    ],
    code: "fn main() -> i64 {\n    let mut lamp: i64 = 0;\n    let p: *mut i64 = &raw mut lamp;\n    unsafe {\n        volatile_write(p, 42);\n        return volatile_read(p);\n    }\n}",
    lines: [
      "এখানে lamp একটা সাধারণ বাক্স, কিন্তু আমরা তাকে যন্ত্রের মতো ব্যবহার করছি।",
      "volatile_write দিয়ে 42 লেখা হলো — যেন বাতি জ্বালানো হলো।",
      "volatile_read দিয়ে পড়ে উত্তর দেওয়া হলো: 42।",
    ],
    remember: "MMIO = বিশেষ ঠিকানায় লিখে যন্ত্র চালানো। volatile মানে ‘এখনই, সত্যি সত্যি’।",
    tryIt: "lamp-এর বদলে অ্যারের খোপে volatile_write করে দেখো।",
    quiz: {
      q: "volatile_write কেন দরকার?",
      options: ["সুন্দর দেখাতে", "যন্ত্রের ঠিকানায় এখনই সত্যি সত্যি লিখতে", "লুপ চালাতে"],
      answer: 1,
      explain: "যন্ত্র অপেক্ষা করে না — লেখাটা এখনই পৌঁছাতে হবে।",
    },
  },
  {
    id: "assembly",
    icon: "hammer",
    title: "ferroc নিজে কীভাবে বানানো?",
    subtitle: "assembly আর self-hosting",
    story: "অনুবাদক ferroc নিজে লেখা হয়েছে assembly দিয়ে — রোবটের সবচেয়ে কাছের ভাষায়, যেখানে প্রতিটা ছোট্ট কাজ আলাদা করে বলতে হয়। এটা অনেক পরিশ্রমের, কিন্তু এতে কোনো লুকানো সাহায্যকারী নেই: পুরো যন্ত্রটা চোখে দেখা যায়।",
    what: [
      "ferroc-এর কোড একটাই ফাইলে: asm/ferroc.s। কোনো Python নেই, কোনো লুকানো লাইব্রেরি নেই — শুধু assembly আর সিস্টেম কল।",
      "ferroc পড়ে তোমার .f ফাইল, লিখে দেয় .s ফাইল (assembly লেখা)। তারপর as আর ld সেটাকে আসল প্রোগ্রাম বানায়।",
      "বড় স্বপ্ন: একদিন Ferrum দিয়েই নতুন ferroc লেখা হবে। এখনকার assembly ferroc হলো বীজ, Ferrum-এ লেখা ferroc হবে গাছ, গাছ নিজেই নিজের বীজ বানাবে। একে বলে self-hosting।",
      "সেজন্য ভাষায় আগে সেই জিনিসগুলো যোগ হচ্ছে, যেগুলো অনুবাদক লিখতে লাগবে: স্লাইস, লেখা (string), গঠন (struct), ফাইল পড়া-লেখা…",
    ],
    code: "// আজ:    assembly ferroc  ->  Ferrum প্রোগ্রাম\n// কাল:    assembly ferroc  ->  Ferrum-এ লেখা ferroc\n// পরশু:   Ferrum ferroc    ->  নিজেই নিজেকে আবার বানায়!",
    lines: [
      "প্রথম ধাপ হয়ে গেছে: বীজ তৈরি।",
      "দ্বিতীয় ধাপের জন্য ভাষাকে আরও বড় হতে হবে।",
      "তৃতীয় ধাপ মানেই Ferrum নিজে নিজের মালিক।",
    ],
    remember: "বীজ (assembly) → গাছ (Ferrum-এ লেখা অনুবাদক) → গাছের নিজের বীজ। এটাই self-hosting।",
    tryIt: "examples ফোল্ডারের প্রতিটা .f ফাইল চালিয়ে দেখো সবগুলোই 42 দেয় কিনা।",
    quiz: {
      q: "self-hosting মানে কী?",
      options: ["নিজের বাড়িতে থাকা", "ভাষা দিয়ে নিজের অনুবাদকই লেখা", "একা খেলা"],
      answer: 1,
      explain: "Ferrum দিয়ে Ferrum-এর অনুবাদক লেখা — গাছ নিজের বীজ নিজে বানায়।",
    },
  },
  {
    id: "struct",
    icon: "backpack",
    title: "struct — এক ব্যাগে অনেক জিনিস",
    subtitle: "নাম দেওয়া খোপওয়ালা ব্যাগ",
    story: "স্কুলের ব্যাগে অনেক খোপ থাকে: একটায় বই, একটায় পানির বোতল, একটায় টিফিন। প্রতিটা খোপের নাম আছে। struct হলো ঠিক এমন ব্যাগ: একটা জিনিসের সব তথ্য একসঙ্গে, প্রতিটার আলাদা নাম। যেমন একটা বিন্দু (Point) মানেই তার x আর y — দুটো সংখ্যা এক ব্যাগে।",
    what: [
      "struct Point { x: i64, y: i64 } মানে: Point নামের নতুন ধরনের ব্যাগ বানাও, তাতে x আর y নামের দুটো খোপ থাকবে।",
      "ব্যাগ ভরতে হয় সব খোপ ভরে: Point { x: 20, y: 22 }। একটা খোপ খালি রাখলে ferroc থামিয়ে দেবে — অর্ধেক ভরা ব্যাগ চলবে না!",
      "খোপের জিনিস দেখতে: p.x মানে p ব্যাগের x খোপ। বদলাতে: p.x = 20; (ব্যাগটা let mut হতে হবে)।",
      "ব্যাগ ফাংশনে পাঠাতে হয় ধার দিয়ে: &Point (শুধু দেখো) বা &mut Point (বদলাতেও পারো)। ট্রাফিক পুলিশ এখানেও পাহারা দেয়।",
      "নাম বড় হাতের অক্ষরে শুরু হয়: Point, Shape — দেখলেই বোঝা যায় এটা একটা ধরন (type)।",
    ],
    code: "struct Point { x: i64, y: i64 }\n\nfn main() -> i64 {\n    let p: Point = Point { x: 20, y: 22 };\n    return p.x + p.y;\n}",
    lines: [
      "প্রথম লাইনে ব্যাগের নকশা: Point-এ x আর y খোপ।",
      "let p দিয়ে আসল ব্যাগ তৈরি, x-এ 20, y-তে 22।",
      "p.x + p.y = 20 + 22 = 42।",
    ],
    remember: "struct = নাম দেওয়া খোপওয়ালা ব্যাগ। সব খোপ ভরতেই হবে, একটাও বাদ নয়।",
    tryIt: "নিজের ব্যাগ বানাও: struct Bag { books: i64, pens: i64 } — তারপর দুটো যোগ করো!",
    quiz: {
      q: "Point { x: 20 } লিখলে কী হবে (y বাদ)?",
      options: ["চলবে, y নিজে নিজে 0 হবে", "ferroc থামিয়ে দেবে — সব খোপ ভরতে হয়", "কম্পিউটার ঘুমিয়ে পড়বে"],
      answer: 1,
      explain: "সব খোপ ভরতেই হবে। অর্ধেক ভরা ব্যাগ Ferrum মানে না — এতে ভুল কমে।",
    },
  },
  {
    id: "enum-match",
    icon: "dice",
    title: "enum আর match — এটা, নাকি ওটা?",
    subtitle: "একটা জিনিস, অনেক রূপ",
    story: "মনে করো একটা আকৃতি: হয় গোল (Circle), নয় চারকোনা (Square), নয়তো কিছুই না (Empty)। একসঙ্গে দুটো হতে পারে না। enum দিয়ে এমন ‘হয় এটা, নয় ওটা’ জিনিস বানানো যায়। আর match হলো সেই জিনিসটা দেখে সিদ্ধান্ত নেওয়া: গোল হলে এই কাজ, চারকোনা হলে ওই কাজ।",
    what: [
      "enum Shape { Circle(i64), Square(i64), Empty } মানে: Shape হয় Circle (সঙ্গে একটা সংখ্যা), নয় Square (সঙ্গে সংখ্যা), নয় Empty (কিছু নেই)।",
      "বানাতে হয় Shape::Circle(4) এভাবে। :: মানে ‘এর ভেতরের’।",
      "match s { Shape::Circle(r) => r * 3, ... } মানে: s যদি Circle হয়, ভেতরের সংখ্যাটা r নামে নাও, উত্তর r * 3।",
      "সবচেয়ে জরুরি নিয়ম: match-এ সব রূপের কথা বলতেই হবে। একটা বাদ গেলে ferroc থামিয়ে দেবে। বাকি সবের জন্য _ ব্যবহার করা যায়। এতে ‘ভুলে গেছি’ ধরনের ভুল হয় না!",
      "Option { Some(i64), None } হলো বিখ্যাত উদাহরণ: ‘জিনিসটা আছে’ নাকি ‘নেই’। খালি (null) বলে বিপজ্জনক জিনিস Ferrum-এ নেই — নেই মানেই None, আর সেটা সামলাতেই হবে।",
    ],
    code: "enum Shape { Circle(i64), Empty }\n\nfn main() -> i64 {\n    let s: Shape = Shape::Circle(42);\n    return match s {\n        Shape::Circle(r) => r,\n        Shape::Empty => 0,\n    };\n}",
    lines: [
      "Shape-এর দুই রূপ: Circle (সংখ্যাসহ) আর Empty।",
      "s বানানো হলো Circle(42) দিয়ে।",
      "match দেখল s হলো Circle, ভেতরের 42 বের করে উত্তর দিল। Empty-র কথাও বলা আছে, তাই ferroc খুশি।",
    ],
    remember: "enum = হয় এটা নয় ওটা। match = সব রূপ সামলাও, একটাও বাদ নয়।",
    tryIt: "enum Pet { Cat(i64), Dog(i64), None } বানিয়ে match দিয়ে উত্তর বের করো!",
    quiz: {
      q: "match-এ একটা রূপ বাদ গেলে কী হয়?",
      options: ["কিছু হয় না", "ferroc থামিয়ে দেয় — সব রূপ বলতে হয়", "উত্তর নিজে নিজে 0 হয়"],
      answer: 1,
      explain: "সব রূপ বলতেই হবে (বা _ দিতে হবে)। এতে ভুলে যাওয়ার ভুল ধরা পড়ে আগেই।",
    },
  },
  {
    id: "tests",
    icon: "flask",
    title: "টেস্ট আর CI — পরীক্ষা দিয়ে যাচাই",
    subtitle: "ভুল ধরার জাল",
    story: "পরীক্ষার আগে তুমি নিজে নিজে প্রশ্ন করে উত্তর মিলিয়ে দেখো। প্রোগ্রামের জন্যও তেমন পরীক্ষা থাকে — টেস্ট (test)। প্রতিটা টেস্ট একটা ছোট প্রোগ্রাম চালিয়ে দেখে উত্তর ঠিক আছে কিনা।",
    what: [
      "Ferrum-এর টেস্ট আছে asm/tests/run_tests.sh ফাইলে। প্রতিটা নতুন জিনিসের জন্য নতুন টেস্ট যোগ হয়।",
      "কিছু টেস্ট দেখে সঠিক প্রোগ্রাম 42 দেয় কিনা। কিছু টেস্ট দেখে ভুল প্রোগ্রামকে ferroc ঠিকমতো থামায় কিনা।",
      "CI (GitHub Actions) হলো দূরের একজন পরীক্ষক: কোড পাঠালেই সে নিজে সব টেস্ট চালিয়ে বলে দেয় পাস না ফেল।",
      "নিয়ম: টেস্ট পাস না করলে ‘হয়ে গেছে’ বলা যাবে না। মুখের কথা নয়, প্রমাণ চাই!",
      "ভুল হলে ferroc এখন বলে দেয় ভুলটা ঠিক কোথায়: ‘error: undefined variable (line 3, column 13)’ — মানে ৩ নম্বর লাইনে, ১৩ নম্বর ঘরে। খাতায় ভুলের জায়গায় দাগ দিয়ে দেওয়ার মতো!",
    ],
    code: "$ make -C asm test\n== ferroc tests: 166 passed, 0 failed ==",
    lines: [
      "এক লাইনের হুকুমে সব টেস্ট চলে।",
      "166টা পাস, 0টা ফেল — মানে এখন পর্যন্ত সব ঠিক আছে।",
      "নতুন ফিচার এলে এই সংখ্যাটা বাড়বে।",
    ],
    remember: "টেস্ট = নিজে নিজে পরীক্ষা। CI = দূরের পরীক্ষক। প্রমাণ ছাড়া ‘হয়ে গেছে’ নয়।",
    tryIt: "নিজে একটা ভুল প্রোগ্রাম লিখে দেখো ferroc কী বলে থামায়।",
    quiz: {
      q: "CI-এর কাজ কী?",
      options: ["গান শোনানো", "কোড পেলেই সব টেস্ট চালিয়ে পাস/ফেল বলা", "ছবি আঁকা"],
      answer: 1,
      explain: "CI প্রতিবার সব টেস্ট চালিয়ে যাচাই করে দেয়।",
    },
  },
  {
    id: "roadmap",
    icon: "map",
    title: "এরপর কী আসছে?",
    subtitle: "Ferrum-এর ভবিষ্যৎ মানচিত্র",
    story: "Ferrum এখন ছোট্ট চারাগাছ। বড় হতে হলে আরও অনেক কিছু শিখতে হবে। প্রতিটা নতুন জিনিস এলে এই পাতায় নতুন পাঠ যোগ হবে — তুমি শুধু এসে পড়লেই হবে।",
    what: [
      "আরও ধরনের সংখ্যা: ছোট সংখ্যা (i32, u8) আর সত্যি/মিথ্যার আলাদা ধরন (bool)।",
      "string — লেখা রাখা আর নাড়াচাড়া করা। অনুবাদক লিখতে এটা খুব লাগবে।",
      "heap আর Box/Vec — দরকারমতো জায়গা নেওয়া, কাজ শেষে নিজে নিজে ফেরত দেওয়া। কোনো আবর্জনা-কুড়ানি (GC) থাকবে না।",
      "শেষ ধাপ: self-hosting — Ferrum দিয়ে Ferrum-এর অনুবাদক।",
    ],
    code: "// আজ যা আছে:  সংখ্যা, বাক্স, সিদ্ধান্ত, লুপ,\n//               অ্যারে, ধার, স্লাইস, পুলিশ,\n//               unsafe, MMIO, struct, enum, match\n// কাল যা আসবে: string, heap, bool…",
    lines: [
      "হয়ে গেছে অনেকটাই — ভিত তৈরি।",
      "এরপর ভাষা বড় হবে, এক ধাপ এক ধাপ করে।",
      "প্রতিটা ধাপে এই শেখার পাতাও বড় হবে।",
    ],
    remember: "ছোট ছোট ধাপ, প্রতিটা ধাপে টেস্ট আর নতুন পাঠ। এভাবেই বড় ভাষা তৈরি হয়।",
    tryIt: "কোনটা আগে চাও — string নাকি struct? ভেবে রাখো!",
    quiz: {
      q: "Ferrum-এ আবর্জনা-কুড়ানি (GC) থাকবে?",
      options: ["হ্যাঁ", "না, কখনোই না", "মাঝে মাঝে"],
      answer: 1,
      explain: "না। জায়গা কখন ছাড়া হবে সেটা আগেই ঠিক থাকবে — হঠাৎ থেমে পরিষ্কার করার দরকার নেই।",
    },
  },
];

// প্রতি কমিটের খবর — নতুনটা সবসময় একদম উপরে।
const updates = [
  {
    date: "১৫ ডিসেম্বর ২০২৬",
    title: "ভুল হলে ferroc এখন ঠিকানা বলে দেয়!",
    body: "আগে ferroc শুধু বলত ‘ভুল আছে’। এখন বলে দেয় ভুলটা কোন লাইনে, কত নম্বর ঘরে: ‘error: undefined variable (line 3, column 13)’। ফলে ভুল খুঁজে পাওয়া অনেক সহজ। টেস্ট বেড়ে হলো 166টা, আর কিছু টেস্ট এখন ভুলের লেখাটাও মিলিয়ে দেখে। পাঠ: ‘টেস্ট আর CI’।",
  },
  {
    date: "১৫ ডিসেম্বর ২০২৬",
    title: "শেখার পাতা নতুন সাজে — আর Ferrum-এর বড় মানচিত্র তৈরি!",
    body: "শেখার পাতার ডিজাইন এখন প্রিমিয়াম: গাঢ় লোহার রঙ, তামার আভা, আর কোথাও ইমোজি নেই — সব জায়গায় পরিষ্কার SVG আইকন। সঙ্গে Ferrum-এর পুরো রোডম্যাপ (ROADMAP.md) তৈরি হলো: কোন ধাপে কী আসবে, শেষ গন্তব্য self-hosting। পাঠ: ‘এরপর কী আসছে?’।",
  },
  {
    date: "১৫ ডিসেম্বর ২০২৬",
    title: "struct, enum আর match এলো!",
    body: "এখন নাম দেওয়া খোপওয়ালা ব্যাগ (struct Point { x, y }) বানানো যায়, ‘হয় এটা নয় ওটা’ জিনিস (enum Shape { Circle(i64), Empty }) বানানো যায়, আর match দিয়ে সব রূপ সামলাতে হয় — একটা বাদ গেলে অনুবাদক থামিয়ে দেয়। Option { Some, None }-ও এখন চলে, তাই খালি (null) নিয়ে ভয় নেই। এই আকারগুলো দিয়েই একদিন Ferrum-এর অনুবাদক Ferrum দিয়েই লেখা হবে। পাঠ: ‘struct’ আর ‘enum আর match’।",
  },
  {
    date: "১৫ ডিসেম্বর ২০২৬",
    title: "unsafe, raw pointer আর MMIO এলো — সঙ্গে এই শেখার পাতা!",
    body: "এখন Ferrum-এ ঠিকানার কাগজ (*mut i64) বানানো যায়, unsafe-এর ভেতরে সেই ঠিকানায় ঢোকা যায়, volatile_write/volatile_read দিয়ে যন্ত্রের দরজায় ঘণ্টা বাজানো যায়, আর 0x দিয়ে hex ঠিকানা লেখা যায়। আর আজ থেকে এই বাংলায় শেখার পাতাটাও চালু হলো — প্রতি কমিটে আপডেট হবে। পাঠ: ‘unsafe আর raw pointer’ আর ‘MMIO’।",
  },
  {
    date: "১৫ ডিসেম্বর ২০২৬",
    title: "রেফারেন্স, স্লাইস আর borrow checker এলো",
    body: "এখন বই ধার দেওয়ার মতো করে জিনিস ধার দেওয়া যায় (&, &mut), অ্যারের জানালা (স্লাইস &[i64]) দিয়ে ফাংশনে পাঠানো যায়, আর ট্রাফিক পুলিশ (borrow checker) ধারের গণ্ডগোল আগেই ধরে ফেলে। পাঠ: ‘রেফারেন্স’, ‘স্লাইস’, ‘Borrow checker’।",
  },
  {
    date: "১৫ ডিসেম্বর ২০২৬",
    title: "অ্যারে এলো — পাহারাদারসহ",
    body: "সারি বাঁধা খোপের আলমারি [i64; N] তৈরি করা যায়। নেই এমন খোপ খুলতে গেলে পাহারাদার থামিয়ে দেয় (panic)। পাঠ: ‘অ্যারে’।",
  },
  {
    date: "১৫ ডিসেম্বর ২০২৬",
    title: "সিদ্ধান্ত, লুপ আর বদলানো যায় এমন বাক্স",
    body: "if/else দিয়ে সিদ্ধান্ত, while/loop দিয়ে বারবার কাজ, let mut দিয়ে বদলানো যায় এমন বাক্স — সব এলো। পাঠ: ‘let mut’, ‘if / else’, ‘while আর loop’।",
  },
  {
    date: "১৫ ডিসেম্বর ২০২৬",
    title: "Ferrum-এর যাত্রা শুরু — আর বড় স্বপ্ন ঠিক হলো",
    body: "assembly দিয়ে লেখা অনুবাদক ferroc তৈরি, প্রথম প্রোগ্রাম 42 উত্তর দিল। আর ঠিক হলো সবচেয়ে বড় স্বপ্ন: একদিন Ferrum নিজেই নিজেকে বানাবে (self-hosting)। পাঠ: ‘কম্পিউটার আর প্রোগ্রাম’, ‘ferroc নিজে কীভাবে বানানো?’।",
  },
];

const bnDigits = "০১২৩৪৫৬৭৮৯";
const toBn = (n) => String(n).replace(/[0-9]/g, (d) => bnDigits[d]);

const doneKey = "ferrum-learning-done";
let done = new Set(JSON.parse(localStorage.getItem(doneKey) || "[]"));
let currentId = location.hash.replace("#", "") || lessons[0].id;
if (!lessons.some((l) => l.id === currentId)) currentId = lessons[0].id;

const lessonList = document.getElementById("lessonList");
const lessonEl = document.getElementById("lesson");
const searchEl = document.getElementById("search");

function escapeHtml(text) {
  return text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;");
}

function saveDone() {
  localStorage.setItem(doneKey, JSON.stringify([...done]));
}

function renderProgress() {
  const pct = Math.round((done.size / lessons.length) * 100);
  document.getElementById("progressText").textContent =
    `${toBn(pct)}% (${toBn(done.size)}/${toBn(lessons.length)} পাঠ শেষ)`;
  document.getElementById("progressBar").style.width = pct + "%";
}

function renderList() {
  const query = searchEl.value.trim().toLowerCase();
  lessonList.innerHTML = "";
  lessons.forEach((lesson, index) => {
    const haystack = (lesson.title + " " + lesson.subtitle + " " + lesson.id).toLowerCase();
    if (query && !haystack.includes(query)) return;
    const button = document.createElement("button");
    button.type = "button";
    button.className = "lesson-link" + (lesson.id === currentId ? " active" : "");
    button.innerHTML =
      `<span class="lesson-icon">${icon(lesson.icon)}</span>` +
      `<span><strong>${toBn(index + 1)}. ${escapeHtml(lesson.title)}</strong>` +
      `<small>${escapeHtml(lesson.subtitle)}</small></span>` +
      (done.has(lesson.id) ? `<span class="done-mark">${icon("check")}</span>` : "");
    button.addEventListener("click", () => selectLesson(lesson.id, true));
    lessonList.appendChild(button);
  });
  if (!lessonList.children.length) {
    lessonList.innerHTML = `<p class="empty-note">${icon("search")} এমন পাঠ পেলাম না। অন্য শব্দ দিয়ে খুঁজো।</p>`;
  }
}

function renderLesson() {
  const index = lessons.findIndex((l) => l.id === currentId);
  const lesson = lessons[index];
  const isDone = done.has(lesson.id);
  lessonEl.innerHTML = `
    <p class="kicker">${icon(lesson.icon)} পাঠ ${toBn(index + 1)} / ${toBn(lessons.length)} · ${escapeHtml(lesson.subtitle)}</p>
    <h2>${escapeHtml(lesson.title)}</h2>
    <div class="story"><h3>${icon("book")} গল্প দিয়ে বুঝি</h3><p>${escapeHtml(lesson.story)}</p></div>
    <h3>${icon("search")} কোনটা কী, বিস্তারিত</h3>
    <ul>${lesson.what.map((item) => `<li>${escapeHtml(item)}</li>`).join("")}</ul>
    <div class="code-head">
      <h3>${icon("code")} কোডে দেখো</h3>
      <button class="copy-button" type="button" id="copyCode">${icon("copy")} কপি করো</button>
    </div>
    <pre><code>${escapeHtml(lesson.code)}</code></pre>
    <h3>${icon("list")} লাইন ধরে ধরে মানে</h3>
    <ul class="line-list">${lesson.lines.map((item) => `<li>${escapeHtml(item)}</li>`).join("")}</ul>
    ${lesson.warning ? `<div class="warning"><h3>${icon("alert")} সাবধান</h3><p>${escapeHtml(lesson.warning)}</p></div>` : ""}
    <div class="remember"><h3>${icon("star")} মনে রাখো</h3><p>${escapeHtml(lesson.remember)}</p></div>
    <h3>${icon("target")} নিজে চেষ্টা করো</h3>
    <p>${escapeHtml(lesson.tryIt)}</p>
    <div class="quiz">
      <h3>${icon("help")} ছোট্ট কুইজ</h3>
      <p><strong>${escapeHtml(lesson.quiz.q)}</strong></p>
      <div class="quiz-options">
        ${lesson.quiz.options.map((option, i) =>
          `<button class="quiz-option" type="button" data-option="${i}">${escapeHtml(option)}</button>`).join("")}
      </div>
      <p id="quizResult" aria-live="polite"></p>
    </div>
    <div class="lesson-actions">
      <button class="button ${isDone ? "" : "primary"}" type="button" id="doneButton">
        ${isDone ? icon("check") + " এই পাঠ শেষ — আবার পড়তে চাইলে পড়ো" : icon("check") + " বুঝেছি, শেষ করলাম"}
      </button>
      ${index > 0 ? `<button class="button" type="button" id="prevButton">${icon("arrowLeft")} আগের পাঠ</button>` : ""}
      ${index < lessons.length - 1 ? `<button class="button" type="button" id="nextButton">পরের পাঠ ${icon("arrowRight")}</button>` : ""}
    </div>
  `;

  document.getElementById("copyCode").addEventListener("click", async (event) => {
    try {
      await navigator.clipboard.writeText(lesson.code);
      event.target.innerHTML = icon("check") + " কপি হয়েছে";
    } catch {
      event.target.textContent = "কপি করা গেল না";
    }
  });

  lessonEl.querySelectorAll(".quiz-option").forEach((button) => {
    button.addEventListener("click", () => {
      const picked = Number(button.dataset.option);
      const result = document.getElementById("quizResult");
      lessonEl.querySelectorAll(".quiz-option").forEach((b) => {
        b.classList.remove("correct", "wrong");
      });
      if (picked === lesson.quiz.answer) {
        button.classList.add("correct");
        result.innerHTML = icon("sparkle") + " " + escapeHtml(lesson.quiz.explain);
      } else {
        button.classList.add("wrong");
        result.innerHTML = icon("lightbulb") + " হয়নি, আরেকবার ভাবো তো!";
      }
    });
  });

  document.getElementById("doneButton").addEventListener("click", () => {
    if (done.has(lesson.id)) done.delete(lesson.id);
    else done.add(lesson.id);
    saveDone();
    renderProgress();
    renderList();
    renderLesson();
  });

  const prev = document.getElementById("prevButton");
  if (prev) prev.addEventListener("click", () => selectLesson(lessons[index - 1].id, true));
  const next = document.getElementById("nextButton");
  if (next) next.addEventListener("click", () => selectLesson(lessons[index + 1].id, true));
}

function selectLesson(id, scroll) {
  currentId = id;
  history.replaceState(null, "", "#" + id);
  renderList();
  renderLesson();
  if (scroll) lessonEl.scrollIntoView({ behavior: "smooth", block: "start" });
}

function renderUpdates() {
  document.getElementById("updateList").innerHTML = updates.map((update) => `
    <div class="update-card">
      <p class="date">${escapeHtml(update.date)}</p>
      <h3>${escapeHtml(update.title)}</h3>
      <p>${escapeHtml(update.body)}</p>
    </div>
  `).join("");
}

searchEl.addEventListener("input", renderList);
document.getElementById("fontButton").addEventListener("click", () => {
  document.body.classList.toggle("big-font");
});

renderProgress();
renderList();
renderLesson();
renderUpdates();
