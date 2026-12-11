import Foundation

/// One reference behind a method. The bibliographic details are data, not translated text.
struct MethodSource: Identifiable, Hashable {
  enum Kind: Hashable {
    case journal, book, database, convention
  }

  let id: String
  let kind: Kind
  let citation: String
  var url: URL?

  init(_ id: String, _ kind: Kind, _ citation: String, url: String? = nil) {
    self.id = id
    self.kind = kind
    self.citation = citation
    self.url = url.flatMap(URL.init(string:))
  }
}

/// Every reference the Method screen cites (docs/ios/08-method.md keeps the same list).
enum MethodSources {
  static let all: [MethodSource] = [
    MethodSource(
      "mifflin1990", .journal,
      "Mifflin MD, St Jeor ST, Hill LA, Scott BJ, Daugherty SA, Koh YO. A new predictive equation for resting energy expenditure in healthy individuals. Am J Clin Nutr. 1990;51(2):241–247."
    ),
    MethodSource(
      "activity", .convention,
      "Activity factors 1.2, 1.375, 1.55 and 1.725: a long-standing convention in nutrition calculators. No single study."
    ),
    MethodSource(
      "merrillwatt1973", .book,
      "Merrill AL, Watt BK. Energy Value of Foods: Basis and Derivation. USDA Agriculture Handbook No. 74. 1955, slightly revised 1973. Sets out the basis of the general factors of 4, 4 and 9 kcal per gram, which go back to W. O. Atwater."
    ),
    MethodSource(
      "iraki2019", .journal,
      "Iraki J, Fitschen P, Espinar S, Helms E. Nutrition recommendations for bodybuilders in the off-season: a narrative review. Sports. 2019;7(7):154.",
      url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC6680710/"),
    MethodSource(
      "morton2018", .journal,
      "Morton RW, et al. A systematic review, meta-analysis and meta-regression of the effect of protein supplementation on resistance training-induced gains in muscle mass and strength in healthy adults. Br J Sports Med. 2018;52(6):376–384.",
      url: "https://pubmed.ncbi.nlm.nih.gov/28698222/"),
    MethodSource(
      "brown1959", .book,
      "Brown RG. Statistical Forecasting for Inventory Control. McGraw-Hill; 1959."),
    MethodSource(
      "holt2004", .journal,
      "Holt CC. Forecasting seasonals and trends by exponentially weighted moving averages. Int J Forecasting. 2004;20(1):5–10. Reprint of a 1957 Office of Naval Research memorandum."
    ),
    MethodSource(
      "muth1960", .journal,
      "Muth JF. Optimal properties of exponentially weighted forecasts. J Am Stat Assoc. 1960;55(290):299–306."
    ),
    MethodSource(
      "fpp3", .book,
      "Hyndman RJ, Athanasopoulos G. Forecasting: Principles and Practice. 3rd ed. OTexts; 2021.",
      url: "https://otexts.com/fpp3/"),
    MethodSource(
      "hackersdiet", .book,
      "Walker J. The Hacker's Diet. 1991. Popularised a trend line that moves 10 % of the way to each new weigh-in.",
      url: "https://www.fourmilab.ch/hackdiet/"),
    MethodSource(
      "leastsquares", .book,
      "Legendre A-M. Nouvelles méthodes pour la détermination des orbites des comètes. 1805. Gauss CF. Theoria motus corporum coelestium in sectionibus conicis solem ambientium. 1809. The method of least squares."
    ),
    MethodSource(
      "drapersmith", .book,
      "Draper NR, Smith H. Applied Regression Analysis. 3rd ed. Wiley; 1998. The standard error of a regression slope."
    ),
    MethodSource(
      "hampel1974", .journal,
      "Hampel FR. The influence curve and its role in robust estimation. J Am Stat Assoc. 1974;69(346):383–393."
    ),
    MethodSource(
      "tukey1977", .book,
      "Tukey JW. Exploratory Data Analysis. Addison-Wesley; 1977. Median-based smoothing and checks."
    ),
    MethodSource(
      "fdc", .database,
      "USDA FoodData Central. U.S. Department of Agriculture. A reference database of food composition.",
      url: "https://fdc.nal.usda.gov/"),
    MethodSource(
      "wishnofsky1958", .journal,
      "Wishnofsky M. Caloric equivalents of gained or lost weight. Am J Clin Nutr. 1958;6(5):542–546."
    ),
    MethodSource(
      "hall2008", .journal,
      "Hall KD. What is the required energy deficit per unit weight loss? Int J Obes. 2008;32(3):573–576.",
      url: "https://pubmed.ncbi.nlm.nih.gov/17848938/"),
    MethodSource(
      "epley1985", .book,
      "Epley B. Poundage chart. In: Boyd Epley Workout. Lincoln, NE: Body Enterprises; 1985:86."),
    MethodSource(
      "lesuer1997", .journal,
      "LeSuer DA, McCormick JH, Mayhew JL, Wasserstein RL, Arnold MD. The accuracy of prediction equations for estimating 1-RM performance in the bench press, squat, and deadlift. J Strength Cond Res. 1997;11(4):211–213."
    ),
  ]

  static func source(_ id: String) -> MethodSource? {
    all.first { $0.id == id }
  }
}
