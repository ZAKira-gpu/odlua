// ─────────────────────────────────────────
// Onboarding Data & Typed Models
// Generated from onboarding-strings.json
// ─────────────────────────────────────────

import 'dart:convert';

class OnboardingCardItem {
  final String title;
  final String sub;
  const OnboardingCardItem({required this.title, required this.sub});
}

class OnboardingListingItem {
  final String title;
  final String meta;
  final String badge;
  const OnboardingListingItem({required this.title, required this.meta, required this.badge});
}

class OnboardingChatItem {
  final String from;
  final String text;
  final String? status;
  const OnboardingChatItem({required this.from, required this.text, this.status});
}

class OnboardingOrderItem {
  final String tag;
  final String title;
  final String meta;
  final List<String> steps;
  const OnboardingOrderItem({
    required this.tag,
    required this.title,
    required this.meta,
    required this.steps,
  });
}

class OnboardingPushItem {
  final String sender;
  final String time;
  final String text;
  const OnboardingPushItem({required this.sender, required this.time, required this.text});
}

class OnboardingProfileItem {
  final String name;
  final String meta;
  final String badge;
  final List<String> products;
  const OnboardingProfileItem({
    required this.name,
    required this.meta,
    required this.badge,
    required this.products,
  });
}

class OnboardingContent {
  final String skip;
  final String next;
  final String start;
  final String login;

  // Screen 1
  final String s1Eyebrow;
  final String s1TitleBefore;
  final String s1TitleHighlight;
  final String s1TitleAfter;
  final String s1Subline;
  final List<OnboardingCardItem> s1Cards;
  final String s1ChipNear;
  final String s1ChipPeople;

  // Screen 2
  final String s2Eyebrow;
  final String s2TitleBefore;
  final String s2TitleHighlight;
  final String s2TitleAfter;
  final String s2Subline;
  final OnboardingListingItem s2Listing;
  final List<OnboardingChatItem> s2Chat;
  final String s2ChipDistance;

  // Screen 3
  final String s3Eyebrow;
  final String s3TitleBefore;
  final String s3TitleHighlight;
  final String s3TitleAfter;
  final String s3Subline;
  final OnboardingOrderItem s3Order;
  final String s3Message;
  final OnboardingPushItem s3Push;

  // Screen 4
  final String s4Eyebrow;
  final String s4TitleBefore;
  final String s4TitleHighlight;
  final String s4TitleAfter;
  final String s4Subline;
  final OnboardingProfileItem s4Profile;
  final String s4Quote;
  final String s4Seal;
  final String s4ChipDistance;

  const OnboardingContent({
    required this.skip,
    required this.next,
    required this.start,
    required this.login,
    required this.s1Eyebrow,
    required this.s1TitleBefore,
    required this.s1TitleHighlight,
    required this.s1TitleAfter,
    required this.s1Subline,
    required this.s1Cards,
    required this.s1ChipNear,
    required this.s1ChipPeople,
    required this.s2Eyebrow,
    required this.s2TitleBefore,
    required this.s2TitleHighlight,
    required this.s2TitleAfter,
    required this.s2Subline,
    required this.s2Listing,
    required this.s2Chat,
    required this.s2ChipDistance,
    required this.s3Eyebrow,
    required this.s3TitleBefore,
    required this.s3TitleHighlight,
    required this.s3TitleAfter,
    required this.s3Subline,
    required this.s3Order,
    required this.s3Message,
    required this.s3Push,
    required this.s4Eyebrow,
    required this.s4TitleBefore,
    required this.s4TitleHighlight,
    required this.s4TitleAfter,
    required this.s4Subline,
    required this.s4Profile,
    required this.s4Quote,
    required this.s4Seal,
    required this.s4ChipDistance,
  });

  static final Map<String, dynamic> _rawJson = jsonDecode(r'''
{
  "de": {
    "common": {
      "skip": "Überspringen",
      "next": "Weiter",
      "start": "Los geht’s",
      "login": "Ich habe schon ein Konto"
    },
    "screen1": {
      "eyebrow": "Real people · Real culture",
      "title_before": "Gutes Essen von ",
      "title_highlight": "nebenan",
      "title_after": ".",
      "subline": "Hausgemachtes, Restaurants, Bäckereien und Höfe – von Menschen aus deiner Nähe.",
      "cards": [
        {
          "title": "Linsensuppe · 3 Portionen",
          "sub": "Share · 2 Türen weiter"
        },
        {
          "title": "Frisches Fladenbrot",
          "sub": "Taste · Bäckerei um die Ecke"
        },
        {
          "title": "Honig aus der Region",
          "sub": "Discover · Hof am Stadtrand"
        }
      ],
      "chip_near": "In deiner Nähe",
      "chip_people": "Echte Menschen"
    },
    "screen2": {
      "eyebrow": "Share",
      "title_before": "",
      "title_highlight": "Teilen",
      "title_after": " statt wegwerfen.",
      "subline": "Zu viel gekocht? Biete es deinen Nachbarn an – immer kostenlos.",
      "listing": {
        "title": "Rote Linsensuppe",
        "meta": "3 Portionen · ab 18 Uhr",
        "badge": "Kostenlos"
      },
      "chat": [
        {
          "from": "neighbour",
          "text": "Hallo! Ist noch Suppe da?"
        },
        {
          "from": "me",
          "text": "Ja, zwei Portionen. Komm um 18 Uhr vorbei!",
          "status": "Gelesen 17:42"
        },
        {
          "from": "neighbour",
          "text": "Danke! Ich bring die Dose zurück."
        }
      ],
      "chip_distance": "2 Türen weiter"
    },
    "screen3": {
      "eyebrow": "Taste",
      "title_before": "Der Geschmack der ",
      "title_highlight": "Heimat",
      "title_after": ", gleich nebenan.",
      "subline": "Bestelle bei Restaurants und Bäckereien aus deiner Nähe – fürs Familienessen oder nur für dich.",
      "order": {
        "tag": "Restaurant",
        "title": "Mezze-Platte für die Familie",
        "meta": "für 6 · Sa 19:00 · Abholung",
        "steps": [
          "Bestellt",
          "Wird gekocht",
          "Abholbereit"
        ]
      },
      "message": "Wir kochen nach dem Rezept meiner Mutter.",
      "push": {
        "sender": "odlua · Restaurant Zaytoun",
        "time": "jetzt",
        "text": "Deine Mezze sind fertig – bis gleich!"
      }
    },
    "screen4": {
      "eyebrow": "Discover",
      "title_before": "Du weißt, ",
      "title_highlight": "wer",
      "title_after": " es gemacht hat.",
      "subline": "Höfe, Imker und Hersteller mit Gesicht und Geschichte – von uns geprüft.",
      "profile": {
        "name": "Hof am Feldrand",
        "meta": "Honig & Gemüse aus der Region · 2 km",
        "badge": "Geprüft",
        "products": [
          "Honig",
          "Eier",
          "Gemüse"
        ]
      },
      "quote": "Unser Hof liegt gleich hinter der Stadt.",
      "seal": "Von odlua geprüft",
      "chip_distance": "2 km von dir"
    }
  },
  "en": {
    "common": {
      "skip": "Skip",
      "next": "Next",
      "start": "Let’s go",
      "login": "I already have an account"
    },
    "screen1": {
      "eyebrow": "Real people · Real culture",
      "title_before": "Good food, made ",
      "title_highlight": "nearby",
      "title_after": ".",
      "subline": "Homemade meals, restaurants, bakeries and farms – from people around you.",
      "cards": [
        {
          "title": "Lentil soup · 3 portions",
          "sub": "Share · two doors down"
        },
        {
          "title": "Fresh flatbread",
          "sub": "Taste · bakery around the corner"
        },
        {
          "title": "Local honey",
          "sub": "Discover · farm at the edge of town"
        }
      ],
      "chip_near": "Near you",
      "chip_people": "Real people"
    },
    "screen2": {
      "eyebrow": "Share",
      "title_before": "",
      "title_highlight": "Share",
      "title_after": ", don’t waste.",
      "subline": "Cooked too much? Offer it to your neighbours – always free.",
      "listing": {
        "title": "Red lentil soup",
        "meta": "3 portions · from 6 pm",
        "badge": "Free"
      },
      "chat": [
        {
          "from": "neighbour",
          "text": "Hi! Is there any soup left?"
        },
        {
          "from": "me",
          "text": "Yes, two portions. Come by at 6!",
          "status": "Read 5:42 pm"
        },
        {
          "from": "neighbour",
          "text": "Thanks! I’ll bring the box back."
        }
      ],
      "chip_distance": "Two doors down"
    },
    "screen3": {
      "eyebrow": "Taste",
      "title_before": "The taste of ",
      "title_highlight": "home",
      "title_after": ", next door.",
      "subline": "Order from restaurants and bakeries near you – for a family dinner or just for you.",
      "order": {
        "tag": "Restaurant",
        "title": "Mezze platter for the family",
        "meta": "for 6 · Sat 7 pm · pick-up",
        "steps": [
          "Ordered",
          "Cooking",
          "Ready"
        ]
      },
      "message": "We cook it the way my mother did.",
      "push": {
        "sender": "odlua · Restaurant Zaytoun",
        "time": "now",
        "text": "Your mezze is ready – see you soon!"
      }
    },
    "screen4": {
      "eyebrow": "Discover",
      "title_before": "Know ",
      "title_highlight": "who",
      "title_after": " made it.",
      "subline": "Farms, beekeepers and makers with a face and a story – checked by us.",
      "profile": {
        "name": "Field’s Edge Farm",
        "meta": "Local honey & vegetables · 2 km",
        "badge": "Verified",
        "products": [
          "Honey",
          "Eggs",
          "Vegetables"
        ]
      },
      "quote": "Our farm is just outside town.",
      "seal": "Verified by odlua",
      "chip_distance": "2 km from you"
    }
  },
  "fr": {
    "common": {
      "skip": "Passer",
      "next": "Suivant",
      "start": "C’est parti",
      "login": "J’ai déjà un compte"
    },
    "screen1": {
      "eyebrow": "Real people · Real culture",
      "title_before": "De la bonne cuisine, ",
      "title_highlight": "tout près",
      "title_after": ".",
      "subline": "Fait maison, restaurants, boulangeries et fermes – par les gens autour de toi.",
      "cards": [
        {
          "title": "Soupe de lentilles · 3 portions",
          "sub": "Share · deux portes plus loin"
        },
        {
          "title": "Pain plat tout frais",
          "sub": "Taste · boulangerie du coin"
        },
        {
          "title": "Miel de la région",
          "sub": "Discover · ferme aux portes de la ville"
        }
      ],
      "chip_near": "Près de chez toi",
      "chip_people": "De vraies personnes"
    },
    "screen2": {
      "eyebrow": "Share",
      "title_before": "",
      "title_highlight": "Partage",
      "title_after": ", ne gaspille pas.",
      "subline": "Trop cuisiné ? Propose-le à tes voisins – toujours gratuit.",
      "listing": {
        "title": "Soupe de lentilles corail",
        "meta": "3 portions · dès 18h",
        "badge": "Gratuit"
      },
      "chat": [
        {
          "from": "neighbour",
          "text": "Salut ! Il reste de la soupe ?"
        },
        {
          "from": "me",
          "text": "Oui, deux portions. Passe à 18h !",
          "status": "Lu 17h42"
        },
        {
          "from": "neighbour",
          "text": "Merci ! Je te rapporte la boîte."
        }
      ],
      "chip_distance": "Deux portes plus loin"
    },
    "screen3": {
      "eyebrow": "Taste",
      "title_before": "Le goût de ",
      "title_highlight": "chez toi",
      "title_after": ", juste à côté.",
      "subline": "Commande auprès des restaurants et boulangeries près de chez toi – pour un repas en famille ou juste pour toi.",
      "order": {
        "tag": "Restaurant",
        "title": "Plateau de mezze pour la famille",
        "meta": "pour 6 · sam. 19h · à retirer",
        "steps": [
          "Commandé",
          "En cuisine",
          "Prêt"
        ]
      },
      "message": "On cuisine selon la recette de ma mère.",
      "push": {
        "sender": "odlua · Restaurant Zaytoun",
        "time": "maintenant",
        "text": "Tes mezze sont prêts – à tout de suite !"
      }
    },
    "screen4": {
      "eyebrow": "Discover",
      "title_before": "Tu sais ",
      "title_highlight": "qui",
      "title_after": " l’a fait.",
      "subline": "Fermes, apiculteurs et artisans avec un visage et une histoire – vérifiés par nous.",
      "profile": {
        "name": "Ferme du Champ",
        "meta": "Miel et légumes de la région · 2 km",
        "badge": "Vérifié",
        "products": [
          "Miel",
          "Œufs",
          "Légumes"
        ]
      },
      "quote": "Notre ferme est juste à côté de la ville.",
      "seal": "Vérifié par odlua",
      "chip_distance": "À 2 km de toi"
    }
  },
  "ar": {
    "common": {
      "skip": "تخطَّ",
      "next": "التالي",
      "start": "لنبدأ",
      "login": "لديّ حساب بالفعل"
    },
    "screen1": {
      "eyebrow": "Real people · Real culture",
      "title_before": "طعام طيّب، يُصنع ",
      "title_highlight": "بقربك",
      "title_after": ".",
      "subline": "أطباق منزلية ومطاعم ومخابز ومزارع، من الناس من حولك.",
      "cards": [
        {
          "title": "شوربة عدس · 3 حصص",
          "sub": "Share · على بُعد بابين"
        },
        {
          "title": "خبز طازج",
          "sub": "Taste · المخبز القريب"
        },
        {
          "title": "عسل من المنطقة",
          "sub": "Discover · مزرعة على أطراف المدينة"
        }
      ],
      "chip_near": "بالقرب منك",
      "chip_people": "ناس حقيقيون"
    },
    "screen2": {
      "eyebrow": "Share",
      "title_before": "",
      "title_highlight": "شارك",
      "title_after": "، ولا تهدر.",
      "subline": "طبخت أكثر من حاجتك؟ اعرضه على جيرانك، مجاناً دائماً.",
      "listing": {
        "title": "شوربة عدس أحمر",
        "meta": "3 حصص · من 18:00",
        "badge": "مجاني"
      },
      "chat": [
        {
          "from": "neighbour",
          "text": "مرحباً! هل بقي شيء من الشوربة؟"
        },
        {
          "from": "me",
          "text": "نعم، حصتان. مرّ عليّ الساعة 6!",
          "status": "قُرئت 17:42"
        },
        {
          "from": "neighbour",
          "text": "شكراً! سأعيد لك العلبة."
        }
      ],
      "chip_distance": "على بُعد بابين"
    },
    "screen3": {
      "eyebrow": "Taste",
      "title_before": "طعم ",
      "title_highlight": "الوطن",
      "title_after": "، بجوارك.",
      "subline": "اطلب من المطاعم والمخابز القريبة منك، لعشاء عائلي أو لك وحدك.",
      "order": {
        "tag": "مطعم",
        "title": "طبق مقبلات للعائلة",
        "meta": "لستة أشخاص · السبت 19:00 · استلام",
        "steps": [
          "تم الطلب",
          "قيد الطبخ",
          "جاهز"
        ]
      },
      "message": "نطبخها على طريقة أمي.",
      "push": {
        "sender": "odlua · مطعم زيتون",
        "time": "الآن",
        "text": "مقبلاتك جاهزة، نراك بعد قليل!"
      }
    },
    "screen4": {
      "eyebrow": "Discover",
      "title_before": "اعرف ",
      "title_highlight": "من",
      "title_after": " صنعه.",
      "subline": "مزارع ونحّالون ومنتجون بوجوه وقصص، نراجعهم قبل البيع.",
      "profile": {
        "name": "مزرعة طرف الحقل",
        "meta": "عسل وخضار من المنطقة · 2 كم",
        "badge": "موثّق",
        "products": [
          "عسل",
          "بيض",
          "خضار"
        ]
      },
      "quote": "مزرعتنا على أطراف المدينة.",
      "seal": "موثّق من odlua",
      "chip_distance": "على بُعد 2 كم"
    }
  }
}
''');

  static OnboardingContent forLanguage(String lang) {
    final effectiveLang = _rawJson.containsKey(lang) ? lang : 'en';
    final map = _rawJson[effectiveLang] as Map<String, dynamic>;
    final common = map['common'] as Map<String, dynamic>;
    final s1 = map['screen1'] as Map<String, dynamic>;
    final s2 = map['screen2'] as Map<String, dynamic>;
    final s3 = map['screen3'] as Map<String, dynamic>;
    final s4 = map['screen4'] as Map<String, dynamic>;

    return OnboardingContent(
      skip: common['skip'] as String,
      next: common['next'] as String,
      start: common['start'] as String,
      login: common['login'] as String,

      s1Eyebrow: s1['eyebrow'] as String,
      s1TitleBefore: s1['title_before'] as String,
      s1TitleHighlight: s1['title_highlight'] as String,
      s1TitleAfter: s1['title_after'] as String,
      s1Subline: s1['subline'] as String,
      s1Cards: (s1['cards'] as List)
          .map((c) => OnboardingCardItem(title: c['title'] as String, sub: c['sub'] as String))
          .toList(),
      s1ChipNear: s1['chip_near'] as String,
      s1ChipPeople: s1['chip_people'] as String,

      s2Eyebrow: s2['eyebrow'] as String,
      s2TitleBefore: s2['title_before'] as String,
      s2TitleHighlight: s2['title_highlight'] as String,
      s2TitleAfter: s2['title_after'] as String,
      s2Subline: s2['subline'] as String,
      s2Listing: OnboardingListingItem(
        title: s2['listing']['title'] as String,
        meta: s2['listing']['meta'] as String,
        badge: s2['listing']['badge'] as String,
      ),
      s2Chat: (s2['chat'] as List)
          .map((ch) => OnboardingChatItem(
                from: ch['from'] as String,
                text: ch['text'] as String,
                status: ch['status'] as String?,
              ))
          .toList(),
      s2ChipDistance: s2['chip_distance'] as String,

      s3Eyebrow: s3['eyebrow'] as String,
      s3TitleBefore: s3['title_before'] as String,
      s3TitleHighlight: s3['title_highlight'] as String,
      s3TitleAfter: s3['title_after'] as String,
      s3Subline: s3['subline'] as String,
      s3Order: OnboardingOrderItem(
        tag: s3['order']['tag'] as String,
        title: s3['order']['title'] as String,
        meta: s3['order']['meta'] as String,
        steps: (s3['order']['steps'] as List).cast<String>(),
      ),
      s3Message: s3['message'] as String,
      s3Push: OnboardingPushItem(
        sender: s3['push']['sender'] as String,
        time: s3['push']['time'] as String,
        text: s3['push']['text'] as String,
      ),

      s4Eyebrow: s4['eyebrow'] as String,
      s4TitleBefore: s4['title_before'] as String,
      s4TitleHighlight: s4['title_highlight'] as String,
      s4TitleAfter: s4['title_after'] as String,
      s4Subline: s4['subline'] as String,
      s4Profile: OnboardingProfileItem(
        name: s4['profile']['name'] as String,
        meta: s4['profile']['meta'] as String,
        badge: s4['profile']['badge'] as String,
        products: (s4['profile']['products'] as List).cast<String>(),
      ),
      s4Quote: s4['quote'] as String,
      s4Seal: s4['seal'] as String,
      s4ChipDistance: s4['chip_distance'] as String,
    );
  }
}
