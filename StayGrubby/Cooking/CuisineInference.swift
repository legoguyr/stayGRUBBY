import Foundation

/// Suggests catalog Cuisines from a Dish name when the user has not chosen one.
///
/// Fully on-device and deterministic: a bundled dish/ingredient lexicon, no network, model or
/// storage. Suggestions are presentation only. They are never written to a Dish automatically;
/// they power the Grub Rank Cuisine filter for Dishes with no Cuisine and are offered as one-tap
/// "Use suggested" choices in the editor. A Cuisine the user set always wins.
///
/// A Dish can count under several cuisines: fusion names match every cuisine they name, and a
/// phrase shared by more than one tradition lists each ("Brisket" → American and Jewish).
/// Weak, widely shared words ("curry", "BBQ", "tacos") count only when nothing stronger
/// matched, so "Japanese Curry" is Japanese, "Korean Tacos" is Korean, and plain "Fish Tacos"
/// is still Mexican. The word in a name is a hint, not the answer; the opt-in AI decides first.
nonisolated enum CuisineInference {
    /// Every suggested catalog Cuisine, strongest first; empty when nothing matches.
    /// Phrases match whole words, longest first, and consume their words, so "French Onion
    /// Soup" is one French phrase and "Korean Fried Chicken" is not Southern fried chicken.
    static func suggestions(for dishName: String) -> [Cuisine] {
        let raw = CuisineCatalog.key(dishName).lowercased().split(separator: " ").map(String.init)
        guard !raw.isEmpty else { return [] }
        let singular = raw.map(singularized)
        var strong: [String: Int] = [:], weak: [String: Int] = [:], index = 0
        while index < raw.count {
            var matched = 1
            for length in stride(from: min(longestPhrase, raw.count - index), through: 1, by: -1) {
                let range = index..<(index + length)
                let phrase = raw[range].joined(separator: " "), singularPhrase = singular[range].joined(separator: " ")
                let ids = (lexicon[phrase] ?? []) + (lexicon[singularPhrase] ?? []).filter { !(lexicon[phrase] ?? []).contains($0) }
                guard !ids.isEmpty else { continue }
                let isWeak = weakPhrases.contains(phrase) || weakPhrases.contains(singularPhrase)
                for id in ids {
                    if isWeak { weak[id, default: 0] += length } else { strong[id, default: 0] += length }
                }
                matched = length; break
            }
            index += matched
        }
        let scores = strong.isEmpty ? weak : strong
        return CuisineCatalog.predefined.filter { scores[$0.id] != nil }
            .sorted { scores[$0.id]! > scores[$1.id]! }
    }

    /// The strongest suggestion, if any.
    static func suggestion(for dishName: String) -> Cuisine? { suggestions(for: dishName).first }

    private static func singularized(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss"), !word.hasSuffix("us") else { return word }
        return String(word.dropLast())
    }

    /// Phrase → every catalog Cuisine it belongs to, in entry order.
    static let lexicon: [String: [String]] = entries.reduce(into: [:]) { result, entry in
        if !(result[entry.0]?.contains(entry.1) ?? false) { result[entry.0, default: []].append(entry.1) }
    }
    private static let longestPhrase = entries.map { $0.0.split(separator: " ").count }.max() ?? 1

    /// Shared across many cuisines; used only when nothing stronger is in the name.
    static let weakPhrases: Set<String> = [
        "curry", "masala", "bbq", "barbecue", "wings", "chicken wings", "ribs", "chorizo", "feta", "satay", "pesto",
        "plantain", "plantains", "casserole", "alla", "parmesan", "dumpling", "dumplings", "spring roll", "egg roll",
        "fried rice", "roti", "kofta", "chai", "chutney", "torta", "pancakes", "waffles", "cheesecake", "brownie",
        "brownies", "buffalo", "gratin", "confit", "hoisin", "sambal", "miso", "salsa verde",
        "croissant", "baguette", "brioche", "galette", "gelato", "fried chicken", "cornbread", "tempeh", "tapas",
        "taco", "tacos", "burrito", "burritos", "quesadilla", "tostada", "nachos", "poke", "ceviche",
        "empanada", "empanadas", "schnitzel", "pierogi", "short rib", "short ribs", "braised short ribs",
        "brisket", "kebab", "kebabs", "kabob", "pastrami", "bagel", "bagels"]

    /// Cuisines a Dish counts under in Grub Rank (December 17, 2026: a Dish can count under
    /// several). The user's own Cuisine comes first and always counts; with AI sorting on, the AI's
    /// cuisines are added alongside it. With no user Cuisine: the AI result, else the lexicon.
    @MainActor static func filterCuisines(name: String, saved: Cuisine?) -> [Cuisine] {
        let ai = CuisineAI.shared.cuisines(for: name)
        guard let saved else { return ai ?? suggestions(for: name) }
        let own = CuisineCatalog.canonical(saved)
        return [own] + (ai ?? []).filter { $0.id != own.id }
    }
    /// Editor suggestions for a Dish name: the AI result when known, else the lexicon.
    @MainActor static func editorSuggestions(for name: String) -> [Cuisine] {
        CuisineAI.shared.cuisines(for: name) ?? suggestions(for: name)
    }

    /// (phrase, cuisine id). Explicit cuisine/place words and dish phrases are both strong
    /// unless listed in `weakPhrases`.
    static let entries: [(String, String)] = {
        var result: [(String, String)] = []
        func add(_ id: String, explicit: [String] = [], dishes: [String]) {
            for phrase in explicit + dishes { result.append((phrase, id)) }
        }
        add("italian", explicit: ["italian", "italy", "tuscan", "sicilian", "roman", "neapolitan", "milanese", "venetian"], dishes: [
            "pasta", "spaghetti", "linguine", "fettuccine", "tagliatelle", "pappardelle", "penne", "rigatoni", "orecchiette",
            "bucatini", "tortellini", "ravioli", "agnolotti", "gnocchi", "lasagna", "lasagne", "risotto", "carbonara",
            "bolognese", "amatriciana", "cacio e pepe", "alla norma", "alla vodka", "puttanesca", "arrabbiata", "pesto",
            "aglio e olio", "alfredo", "parmigiana", "parmesan", "osso buco", "saltimbocca", "piccata", "marsala",
            "pizza", "margherita", "calzone", "focaccia", "bruschetta", "caprese", "arancini", "polenta", "tiramisu",
            "panna cotta", "cannoli", "gelato", "affogato", "minestrone", "ribollita", "porchetta", "burrata", "prosciutto",
            "cacciatore", "frittata", "biscotti", "panzanella", "vitello tonnato", "alla", "al forno"])
        add("french", explicit: ["french", "france", "provencal", "parisian", "lyonnaise"], dishes: [
            "coq au vin", "boeuf bourguignon", "bourguignon", "ratatouille", "quiche", "croissant", "crepe", "souffle",
            "cassoulet", "bouillabaisse", "confit", "creme brulee", "tarte tatin", "croque monsieur", "croque madame", "french toast", "pain perdu", "french onion soup", "onion soup",
            "nicoise", "gratin", "dauphinoise", "beurre blanc", "bearnaise", "hollandaise", "vichyssoise", "steak frites",
            "moules", "madeleine", "macaron", "profiterole", "eclair", "mille feuille", "pot au feu", "blanquette",
            "au poivre", "meuniere", "galette", "clafoutis", "baguette", "brioche", "short rib", "short ribs", "braised short ribs"])
        add("spanish", explicit: ["spanish", "spain", "catalan", "andalusian", "basque"], dishes: [
            "paella", "gazpacho", "patatas bravas", "tortilla espanola", "croqueta", "gambas al ajillo", "chorizo",
            "jamon", "pan con tomate", "salmorejo", "fideua", "crema catalana", "pimientos de padron", "albondigas", "tapas"])
        add("greek", explicit: ["greek", "greece"], dishes: [
            "moussaka", "souvlaki", "spanakopita", "tzatziki", "gyro", "gyros", "pastitsio", "dolmades", "avgolemono",
            "horiatiki", "baklava", "loukoumades", "saganaki", "keftedes", "feta", "kleftiko", "tiropita", "gigantes"])
        add("mediterranean", explicit: ["mediterranean"], dishes: [])
        add("israeli", explicit: ["israeli", "israel"], dishes: [
            "shakshuka", "sabich", "jachnun", "malawach", "bourekas", "challah", "rugelach", "schnitzel in pita", "amba"])
        add("jewish", explicit: ["jewish", "ashkenazi", "sephardic", "kosher deli", "passover", "hanukkah", "shabbat"], dishes: [
            "matzo ball soup", "matzo ball", "matzah ball soup", "matzo brei", "latke", "latkes", "kugel", "noodle kugel",
            "brisket", "challah", "babka", "rugelach", "knish", "knishes", "gefilte fish", "blintz", "blintzes", "cholent",
            "hamantaschen", "kreplach", "pastrami", "chopped liver", "bagel", "bagels", "bagels and lox", "lox", "tzimmes",
            "kasha varnishkes", "sufganiyot", "short rib", "short ribs", "braised short ribs"])
        add("middle-eastern", explicit: ["middle eastern", "arabic", "levantine"], dishes: [
            "hummus", "falafel", "shawarma", "baba ganoush", "baba ghanoush", "za atar", "zaatar", "mansaf", "kabsa",
            "mujadara", "shish tawook", "labneh", "kibbeh", "fattoush", "muhammara", "kebab", "kebabs", "kabob"])
        add("persian", explicit: ["persian", "iranian", "iran"], dishes: [
            "tahdig", "ghormeh sabzi", "fesenjan", "joojeh", "joojeh kabab", "koobideh", "kabab koobideh", "zereshk polo",
            "ash reshteh", "kuku sabzi", "sabzi polo", "tachin", "mast o khiar", "baghali polo"])
        add("lebanese", explicit: ["lebanese", "lebanon"], dishes: ["tabbouleh", "tabouli", "manakish", "kafta", "toum"])
        add("turkish", explicit: ["turkish", "ottoman"], dishes: [
            "doner", "lahmacun", "pide", "iskender", "kofte", "borek", "manti", "menemen", "simit", "kunefe", "adana kebab",
            "imam bayildi", "cilbir", "turkish delight"])
        add("moroccan", explicit: ["moroccan", "morocco"], dishes: [
            "tagine", "tajine", "couscous", "harira", "bastilla", "pastilla", "chermoula", "ras el hanout", "zaalouk", "msemen"])
        add("mexican", explicit: ["mexican", "mexico", "oaxacan", "yucatan"], dishes: [
            "taco", "tacos", "burrito", "quesadilla", "enchilada", "tamale", "tamales", "fajita", "nachos", "guacamole",
            "salsa verde", "pico de gallo", "mole", "pozole", "posole", "carnitas", "al pastor", "barbacoa", "birria",
            "chilaquiles", "elote", "esquites", "tostada", "tostadas", "chimichanga", "burritos", "quesadillas", "sopes", "huevos rancheros", "carne asada",
            "churro", "tres leches", "horchata", "flautas", "taquitos", "tortilla soup", "cochinita pibil", "queso fundido",
            "chile relleno", "chiles rellenos", "tinga", "menudo", "torta", "aguachile", "ceviche", "empanada", "empanadas"])
        add("tex-mex", explicit: ["tex mex", "texmex"], dishes: [
            "fajita", "fajitas", "nachos", "chili con carne", "chimichanga", "queso", "crunchy taco", "hard shell tacos",
            "frito pie", "taco salad", "seven layer dip", "breakfast taco", "breakfast tacos", "burrito", "burritos"])
        add("latin-american", explicit: ["latin american", "latin", "colombian", "venezuelan", "salvadoran", "argentinian", "argentine", "chilean"], dishes: [
            "arepa", "arepas", "pupusa", "pupusas", "empanada", "empanadas", "chimichurri", "asado", "bandeja paisa",
            "tostones", "plantain", "plantains", "alfajores", "dulce de leche", "milanesa", "choripan"])
        add("peruvian", explicit: ["peruvian", "peru", "nikkei"], dishes: [
            "ceviche", "lomo saltado", "aji de gallina", "anticuchos", "causa", "pollo a la brasa", "tiradito",
            "papa a la huancaina", "chaufa", "arroz chaufa", "leche de tigre", "pisco"])
        add("brazilian", explicit: ["brazilian", "brazil"], dishes: [
            "feijoada", "pao de queijo", "moqueca", "picanha", "coxinha", "brigadeiro", "acai bowl", "churrasco",
            "farofa", "vatapa", "pastel de feira"])
        add("portuguese", explicit: ["portuguese", "portugal", "lisbon"], dishes: [
            "pasteis de nata", "pastel de nata", "bacalhau", "caldo verde", "francesinha", "piri piri", "peri peri",
            "bifana", "arroz de marisco", "cataplana", "chourico"])
        add("caribbean", explicit: ["caribbean", "jamaican", "jamaica", "cuban", "puerto rican", "trinidadian", "haitian", "dominican"], dishes: [
            "jerk", "ackee", "saltfish", "oxtail stew", "curry goat", "rice and peas", "mofongo", "ropa vieja", "tostones",
            "plantain", "plantains", "roti", "doubles", "griot", "pernil", "arroz con pollo", "cubano", "picadillo", "sofrito"])
        add("indian", explicit: ["indian", "india", "punjabi", "goan", "keralan", "bengali", "gujarati"], dishes: [
            "curry", "tikka", "tikka masala", "masala", "butter chicken", "korma", "vindaloo", "biryani", "biriyani",
            "dal", "dhal", "daal", "naan", "chapati", "paratha", "samosa", "pakora", "bhaji", "paneer", "saag", "palak",
            "chana", "chole", "aloo", "gobi", "tandoori", "rogan josh", "jalfrezi", "madras", "dosa", "idli", "sambar",
            "raita", "chutney", "pulao", "kheer", "gulab jamun", "lassi", "chai", "rajma", "keema", "kofta", "makhani", "dhansak"])
        add("chinese", explicit: ["chinese", "china", "sichuan", "szechuan", "cantonese", "hunan", "shanghai", "beijing", "peking", "taiwanese"], dishes: [
            "kung pao", "mapo tofu", "general tso", "orange chicken", "sweet and sour", "chow mein", "lo mein", "chow fun",
            "fried rice", "dumpling", "dumplings", "potsticker", "potstickers", "wonton", "wontons", "bao", "char siu",
            "dim sum", "siu mai", "shumai", "xiao long bao", "hot pot", "dan dan", "egg roll", "spring roll", "egg foo young",
            "moo shu", "mongolian beef", "beef and broccoli", "hoisin", "scallion pancake", "congee", "jiaozi",
            "zongzi", "mooncake", "lions head", "twice cooked pork", "cashew chicken", "sesame chicken",
            "hot and sour soup", "egg drop soup", "kung po"])
        add("japanese", explicit: ["japanese", "japan", "tokyo", "osaka"], dishes: [
            "sushi", "sashimi", "maki", "nigiri", "temaki", "ramen", "udon", "soba", "tempura", "teriyaki", "tonkatsu",
            "katsu", "katsu curry", "karaage", "gyoza", "yakitori", "miso", "okonomiyaki", "takoyaki", "donburi",
            "katsudon", "oyakodon", "gyudon", "onigiri", "edamame", "matcha", "mochi", "shabu shabu", "sukiyaki",
            "yakisoba", "chirashi", "unagi", "dashi", "tamagoyaki", "omurice", "furikake", "ponzu"])
        add("korean", explicit: ["korean", "korea", "seoul"], dishes: [
            "bibimbap", "bulgogi", "kimchi", "kimchi fried rice", "korean bbq", "korean barbecue", "galbi", "kalbi", "japchae", "tteokbokki", "gochujang", "kimbap", "gimbap",
            "samgyeopsal", "jjigae", "sundubu", "bossam", "pajeon", "mandu", "dakgalbi", "korean fried chicken",
            "jajangmyeon", "naengmyeon", "doenjang", "banchan", "hotteok"])
        add("thai", explicit: ["thai", "thailand", "bangkok"], dishes: [
            "pad thai", "pad see ew", "pad kra pao", "pad krapow", "green curry", "red curry", "yellow curry", "massaman",
            "panang", "penang curry", "tom yum", "tom kha", "som tam", "larb", "khao soi", "khao pad", "drunken noodles",
            "mango sticky rice", "satay", "pad prik", "gaeng", "kai jeow"])
        add("vietnamese", explicit: ["vietnamese", "vietnam", "saigon", "hanoi"], dishes: [
            "pho", "banh mi", "bun cha", "bun bo hue", "goi cuon", "summer roll", "summer rolls", "banh xeo", "com tam",
            "bun thit nuong", "cha gio", "nuoc cham", "ca kho", "cao lau", "banh cuon"])
        add("hawaiian", explicit: ["hawaiian", "hawaii", "aloha"], dishes: [
            "poke", "poke bowl", "loco moco", "spam musubi", "musubi", "kalua pork", "kalua pig", "huli huli chicken",
            "plate lunch", "malasada", "malasadas", "haupia", "lau lau", "laulau", "shoyu chicken", "garlic shrimp"])
        add("filipino", explicit: ["filipino", "philippine", "philippines", "pinoy"], dishes: [
            "adobo", "sinigang", "lumpia", "pancit", "kare kare", "lechon", "sisig", "halo halo", "tocino", "longganisa",
            "tapsilog", "silog", "bistek", "ube", "bibingka", "puto", "kinilaw", "menudo filipino"])
        add("indonesian", explicit: ["indonesian", "indonesia", "balinese", "javanese"], dishes: [
            "nasi goreng", "mie goreng", "rendang", "gado gado", "sambal", "soto ayam", "tempeh", "babi guling", "bakso",
            "nasi uduk", "ayam penyet", "martabak"])
        add("malaysian", explicit: ["malaysian", "malaysia", "penang", "singaporean", "singapore"], dishes: [
            "laksa", "nasi lemak", "char kway teow", "roti canai", "hainanese chicken rice", "rojak",
            "mee goreng", "kaya toast", "chili crab", "chilli crab", "bak kut teh"])
        add("ethiopian", explicit: ["ethiopian", "ethiopia", "eritrean"], dishes: [
            "injera", "doro wat", "wat", "tibs", "kitfo", "shiro", "berbere", "misir", "gomen", "niter kibbeh"])
        add("west-african", explicit: ["west african", "nigerian", "nigeria", "ghanaian", "ghana", "senegalese", "ivorian"], dishes: [
            "jollof", "egusi", "fufu", "suya", "puff puff", "waakye", "thieboudienne", "yassa", "kelewele", "moi moi",
            "banku", "groundnut stew", "peanut stew", "pepper soup", "attieke", "chin chin"])
        add("southern-soul-food", explicit: ["southern", "soul food"], dishes: [
            "fried chicken", "chicken and waffles", "biscuits and gravy", "collard greens", "collards", "cornbread",
            "grits", "shrimp and grits", "chicken fried steak", "country fried steak", "hush puppies", "black eyed peas",
            "hoppin john", "candied yams", "peach cobbler", "sweet potato pie", "pimento cheese", "fried green tomatoes",
            "chitlins", "banana pudding", "smothered pork chops", "mac and cheese", "macaroni and cheese", "pecan pie"])
        add("cajun-creole", explicit: ["cajun", "creole", "louisiana", "new orleans", "nola"], dishes: [
            "gumbo", "jambalaya", "etouffee", "po boy", "po boys", "beignet", "beignets", "boudin", "andouille",
            "red beans and rice", "crawfish", "dirty rice", "muffuletta", "remoulade", "maque choux", "blackened"])
        add("eastern-european", explicit: ["eastern european", "polish", "poland", "ukrainian", "ukraine", "russian", "russia", "hungarian", "hungary", "czech", "romanian", "georgian", "balkan", "serbian"], dishes: [
            "pierogi", "pierogies", "borscht", "borsch", "goulash", "paprikash", "chicken paprikash", "beef stroganoff",
            "stroganoff", "kielbasa", "golabki", "cabbage rolls", "stuffed cabbage", "blini", "pelmeni", "vareniki",
            "khachapuri", "khinkali", "cevapi", "burek", "chicken kiev", "kasha", "babka", "latke", "latkes", "blintz", "blintzes"])
        add("german", explicit: ["german", "germany", "bavarian", "austrian", "austria", "alsatian"], dishes: [
            "schnitzel", "wiener schnitzel", "bratwurst", "sauerbraten", "spaetzle", "spatzle", "pretzel", "pretzels",
            "sauerkraut", "currywurst", "kasespatzle", "strudel", "apple strudel", "black forest cake", "rouladen",
            "schweinshaxe", "kartoffelsalat", "jagerschnitzel", "flammkuchen", "lebkuchen", "stollen"])
        add("british-irish", explicit: ["british", "english", "england", "irish", "ireland", "scottish", "scotland", "welsh", "london"], dishes: [
            "fish and chips", "shepherds pie", "cottage pie", "bangers and mash", "full english", "full english breakfast",
            "sunday roast", "yorkshire pudding", "beef wellington", "toad in the hole", "scotch egg", "scotch eggs",
            "sticky toffee pudding", "scones", "scone", "trifle", "cornish pasty", "ploughmans", "irish stew",
            "colcannon", "soda bread", "boxty", "haggis", "eton mess", "bubble and squeak", "welsh rarebit", "crumpets",
            "steak and ale pie", "banoffee pie", "coronation chicken"])
        add("american", explicit: ["american", "usa", "texas", "californian", "new england", "nashville", "buffalo"], dishes: [
            "burger", "burgers", "cheeseburger", "hamburger", "smash burger", "hot dog", "hot dogs", "bbq", "barbecue",
            "brisket", "pastrami", "bagel", "bagels", "pulled pork", "ribs", "meatloaf", "pot roast", "buffalo wings", "chicken wings", "wings",
            "clam chowder", "lobster roll", "philly cheesesteak", "cheesesteak", "sloppy joe", "chili con carne",
            "pancakes", "waffles", "french dip", "apple pie", "brownie", "brownies", "chocolate chip cookies",
            "cheesecake", "new york cheesecake", "smores", "blt", "club sandwich", "grilled cheese", "corn dog", "tater tots", "casserole",
            "cobb salad", "caesar salad", "cinnamon rolls", "deviled eggs", "coleslaw", "potato salad", "nachos supreme"])
        return result
    }()
}
