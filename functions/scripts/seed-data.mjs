// Seed data. Quests and badges come from the SDD (Appendix A). Cafés here are
// FICTIONAL SAMPLES for development only: every one has isSample: true and the
// app labels them "Sample". Replace them with the curated list via the admin
// CSV import before launch.

const q = (id, category, title, extra = {}) => ({
  id, category, title, instructions: title, type: "single", proof: "photo",
  xpReward: 50, timeLimitMin: 30, isActive: true, ...extra,
});

const cat = {
  photo: "photo_color", drink: "drink_food", detail: "cafe_detail", social: "social_selfie", time: "time_visit",
};

export const badges = [
  { id: "color_hunter", name: "Color Hunter", description: "Completed a Photo and Color quest.", rarity: "common", icon: "palette" },
  { id: "menu_explorer", name: "Menu Explorer", description: "Completed a Drink and Food quest.", rarity: "common", icon: "local_cafe" },
  { id: "detail_detective", name: "Detail Detective", description: "Completed a Café Detail quest.", rarity: "common", icon: "search" },
  { id: "social_butterfly", name: "Social Butterfly", description: "Completed a Social and Selfie quest.", rarity: "common", icon: "asset:social_butterfly" },
  { id: "time_keeper", name: "Time Keeper", description: "Completed a Time and Visit quest.", rarity: "common", icon: "schedule" },
  { id: "early_bird", name: "Early Bird", description: "Checked in before 9 AM and completed the quest.", rarity: "rare", icon: "wb_twilight" },
  { id: "night_owl", name: "Night Owl", description: "Checked in after 8 PM and completed the quest.", rarity: "rare", icon: "asset:night_owl" },
  { id: "rainbow_brew", name: "Rainbow Brew", description: "Completed the Rainbow Brew combo.", rarity: "rare", icon: "looks" },
  { id: "early_explorer", name: "Early Explorer", description: "Completed the Early Explorer combo.", rarity: "rare", icon: "explore" },
  { id: "cafe_hopper", name: "Café Hopper", description: "Completed the Café Hopper combo.", rarity: "rare", icon: "directions_walk" },
  { id: "night_artist", name: "Night Artist", description: "Completed the Night Artist combo.", rarity: "rare", icon: "brush" },
  { id: "full_experience", name: "Full Experience", description: "Completed the Full Experience combo.", rarity: "rare", icon: "workspace_premium" },
];

const photo = (n, title) => q(`pc${String(n).padStart(2, "0")}`, cat.photo, title, { badgeId: "color_hunter" });
const drink = (n, title) => q(`df${String(n).padStart(2, "0")}`, cat.drink, title, { badgeId: "menu_explorer" });
const detail = (n, title) => q(`cd${String(n).padStart(2, "0")}`, cat.detail, title, { badgeId: "detail_detective" });
const social = (n, title, extra) => q(`ss${String(n).padStart(2, "0")}`, cat.social, title, { badgeId: "social_butterfly", ...extra });
const time = (n, title, extra) => q(`tv${String(n).padStart(2, "0")}`, cat.time, title, { badgeId: "time_keeper", ...extra });

export const quests = [
  photo(1, "Snap a drink with something green in the frame."),
  photo(2, "Find something red in the café and shoot it with your cup."),
  photo(3, "Photograph your drink next to a plant."),
  photo(4, "Capture your cup in natural sunlight."),
  photo(5, "Take a top-down shot of your drink."),
  photo(6, "Find something yellow and include it in your photo."),
  photo(7, "Snap your drink against a blue background."),
  photo(8, "Photograph your cup's reflection."),
  photo(9, "Capture the steam from a hot drink."),
  photo(10, "Take a photo with exactly three colors in the frame."),
  drink(1, "Order the café's best-seller."),
  drink(2, "Try a drink you have never ordered before."),
  drink(3, "Order something iced."),
  drink(4, "Order something hot."),
  drink(5, "Try a non-coffee drink (matcha, chocolate)."),
  drink(6, "Pair your drink with a pastry."),
  drink(7, "Order the smallest size on the menu."),
  drink(8, "Try a drink with an add-on (extra shot, syrup)."),
  drink(9, "Order a local Cebu-inspired item, if available."),
  drink(10, "Capture latte art (heart, leaf or tulip)."),
  detail(1, "Photograph the café's logo."),
  detail(2, "Find and snap the menu board."),
  detail(3, "Capture a mural or wall art."),
  detail(4, "Photograph the coffee machine."),
  detail(5, "Find a book or magazine in the café."),
  detail(6, "Snap the café's most unique chair or seat."),
  detail(7, "Photograph the café's signage outside."),
  detail(8, "Find a plant or flower display."),
  detail(9, "Capture the counter or pastry display."),
  detail(10, "Spot something with the café's name on it (cup, sleeve, napkin)."),
  social(1, "Take a selfie with your cup."),
  social(2, "Snap a photo with a friend at the café."),
  social(3, "Photograph two cups clinking."),
  social(4, "Get a photo with the café sign behind you."),
  social(5, "Take a \"hands only\" shot holding your drink."),
  social(6, "Write a one-line review after your visit.", { proof: "photo_note", instructions: "Snap your drink, then write a one-line review of your visit." }),
  social(7, "Rate your drink right after the first sip.", { proof: "photo_note", instructions: "Photograph your drink and rate it (for example \"4/5, smooth and nutty\") right after the first sip." }),
  social(8, "Recommend this café to a friend in the app.", { isActive: false, inactiveReason: "Needs an in-app friends feature (Phase 2)." }),
  social(9, "Thank the barista and leave an in-app shoutout.", { proof: "photo_note", instructions: "Thank your barista, snap your drink, and write a short shoutout." }),
  social(10, "Snap your table setup (laptop, book, notebook)."),
  time(1, "Early Bird: check in before 9 AM.", { timeRule: { beforeHour: 9 }, badgeId: "early_bird", instructions: "Check in before 9 AM, then snap your morning cup." }),
  time(2, "Night Owl: check in after 8 PM.", { timeRule: { afterHour: 20 }, badgeId: "night_owl", instructions: "Check in after 8 PM, then snap your evening cup." }),
  time(3, "Weekend Warrior: visit on a Saturday or Sunday.", { timeRule: { weekdays: [6, 7] }, instructions: "Visit on a Saturday or Sunday and snap your drink." }),
  time(4, "Rainy Day Sip: check in on a rainy day.", { isActive: false, inactiveReason: "Needs a weather data source to verify rain." }),
  time(5, "Stay 30 minutes (check in and check out).", { timeRule: { minStayMinutes: 30 }, timeLimitMin: 60, instructions: "Stay at least 30 minutes after checking in, then snap your table before you leave." }),
  time(6, "Visit two different cafés in one day.", { timeRule: { minCafesToday: 2 }, instructions: "Check in at another café earlier today, then snap your drink here." }),
  time(7, "Return to the same café within 7 days.", { timeRule: { returnWithinDays: 7 }, instructions: "Come back within 7 days of your last visit and snap your drink." }),
  time(8, "Monday Fuel: check in on a Monday.", { timeRule: { weekdays: [1] }, instructions: "Check in on a Monday and snap your Monday fuel." }),
  time(9, "Visit during the café's happy hour or promo.", { isActive: false, inactiveReason: "Needs café promo schedules (merchant portal, Phase 2)." }),
  time(10, "Be the first explorer to check in at this café today.", { timeRule: { firstCheckInToday: true }, instructions: "Be the first KapeQuest explorer to check in here today, then snap your drink." }),
  // Combo quests: completed when every part is done in the same week.
  { id: "combo_rainbow_brew", type: "combo", category: "combo", title: "Rainbow Brew", instructions: "Snap a green, a red and a yellow item plus your drink.", parts: ["pc01", "pc02", "pc06"], badgeId: "rainbow_brew", xpReward: 100, timeLimitMin: 30, isActive: true },
  { id: "combo_early_explorer", type: "combo", category: "combo", title: "Early Explorer", instructions: "Check in before 9 AM, try a new drink and photograph the café logo.", parts: ["tv01", "df02", "cd01"], badgeId: "early_explorer", xpReward: 100, timeLimitMin: 30, isActive: true },
  { id: "combo_cafe_hopper", type: "combo", category: "combo", title: "Café Hopper", instructions: "Visit two cafés in one day, one iced and one hot drink, with a cup selfie.", parts: ["tv06", "df03", "df04", "ss01"], badgeId: "cafe_hopper", xpReward: 100, timeLimitMin: 30, isActive: true },
  { id: "combo_night_artist", type: "combo", category: "combo", title: "Night Artist", instructions: "Check in after 8 PM, capture latte art and photograph a mural.", parts: ["tv02", "df10", "cd03"], badgeId: "night_artist", xpReward: 100, timeLimitMin: 30, isActive: true },
  { id: "combo_full_experience", type: "combo", category: "combo", title: "Full Experience", instructions: "Order the best-seller with a pastry, stay 30 minutes, take a friend photo and write a one-line review.", parts: ["df01", "df06", "tv05", "ss02", "ss06"], badgeId: "full_experience", xpReward: 100, timeLimitMin: 30, isActive: true },
];

const week = (open, close) => Object.fromEntries(["mon", "tue", "wed", "thu", "fri", "sat", "sun"].map((d) => [d, { open, close }]));

// Fictional cafés at plausible Cebu City coordinates. NOT real businesses.
export const sampleCafes = [
  { id: "sample-lahug-ledger", name: "The Ledger Roastery (Sample)", address: "Salinas Drive, Lahug, Cebu City", lat: 10.3302, lng: 123.9065, amenities: ["wifi", "outlets"], is24h: false, hours: week("07:00", "22:00"), verified: true, description: "Bright two-level roastery with long communal tables and plenty of plugs." },
  { id: "sample-itpark-nightshift", name: "Nightshift Brew Bar (Sample)", address: "Cebu IT Park, Apas, Cebu City", lat: 10.3289, lng: 123.9056, amenities: ["wifi", "outlets"], is24h: true, hours: {}, verified: true, description: "Open around the clock for night-shift crews and late study sessions." },
  { id: "sample-banilad-quietleaf", name: "Quiet Leaf Café (Sample)", address: "A.S. Fortuna Street, Banilad, Mandaue", lat: 10.3436, lng: 123.9140, amenities: ["wifi", "quiet", "outlets"], is24h: false, hours: week("08:00", "21:00"), verified: true, description: "Library-calm café with a no-calls policy and garden seating." },
  { id: "sample-capitol-tablea", name: "Tablea & Co. (Sample)", address: "Escario Street, Capitol Site, Cebu City", lat: 10.3157, lng: 123.8914, amenities: ["wifi"], is24h: false, hours: week("09:00", "20:00"), verified: false, description: "Tablea hot chocolate, local pastries and a cozy front porch." },
  { id: "sample-mabolo-moka", name: "Moka Pot Corner (Sample)", address: "Pope John Paul II Ave, Mabolo, Cebu City", lat: 10.3175, lng: 123.9140, amenities: ["quiet"], is24h: false, hours: week("07:30", "19:00"), verified: false, description: "Small stovetop-coffee bar with six seats and great pour-overs." },
  { id: "sample-busay-ridge", name: "Ridge View Coffee (Sample)", address: "Transcentral Highway, Busay, Cebu City", lat: 10.3720, lng: 123.8730, amenities: ["quiet"], is24h: false, hours: { ...week("10:00", "22:00"), mon: undefined }, verified: true, description: "Mountain-view terrace above the city lights. Bring a jacket." },
  { id: "sample-colon-heritage", name: "Heritage Grind (Sample)", address: "Colon Street, Cebu City", lat: 10.2969, lng: 123.9010, amenities: ["wifi"], is24h: false, hours: week("06:30", "18:00"), verified: false, description: "Espresso bar in a restored heritage building on the oldest street." },
  { id: "sample-ayala-commons", name: "Commons Coffee Lab (Sample)", address: "Cebu Business Park, Cebu City", lat: 10.3181, lng: 123.9050, amenities: ["wifi", "outlets", "quiet"], is24h: false, hours: week("07:00", "23:00"), verified: true, description: "Specialty coffee lab with focus booths and a slow-bar counter." },
  { id: "sample-talamban-study", name: "Study Hall Café (Sample)", address: "Gov. M. Cuenco Ave, Talamban, Cebu City", lat: 10.3540, lng: 123.9115, amenities: ["wifi", "outlets", "quiet"], is24h: true, hours: {}, verified: true, description: "24/7 student favourite near the universities with quiet zones." },
  { id: "sample-guadalupe-sunrise", name: "Sunrise Kapehan (Sample)", address: "V. Rama Ave, Guadalupe, Cebu City", lat: 10.3205, lng: 123.8870, amenities: [], is24h: false, hours: week("05:30", "14:00"), verified: false, description: "Early-morning kapehan serving barako and pan de sal." },
  { id: "sample-srp-seabreeze", name: "Seabreeze Brews (Sample)", address: "South Road Properties, Cebu City", lat: 10.2770, lng: 123.8830, amenities: ["wifi", "outlets"], is24h: false, hours: week("09:00", "22:00"), verified: false, description: "Seaside café with sunset views and iced flights." },
  { id: "sample-lahug-matcha", name: "Matcha Garden (Sample)", address: "Gorordo Avenue, Lahug, Cebu City", lat: 10.3265, lng: 123.8990, amenities: ["quiet", "outlets"], is24h: false, hours: week("10:00", "21:00"), verified: true, description: "Matcha and hojicha bar with a quiet indoor garden." },
];
