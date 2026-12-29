# The showcase page's words, English and Hebrew (formal, gender-neutral). A figure: (picture, caption_en,
# caption_he[, "wide"]); "name*" = name_en / name_he (the screen in the page's language).
import json
import math
import os

_REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def _setup_gb():
    """A new player's setup, in GB: (its download, the free disk to ask for), from the pins the game itself downloads by
    (modern-iaf/docs/ground-package.md): the ground and the scenery. Beside them the textures (497 MB) and the F-15's
    model (34 MB). The optional Epic Fury map, off at first, is not counted."""
    pins = []
    for name in ("israel", "scenery"):
        with open(os.path.join(_REPO, "crates/iaf-tools/data/ground", name + ".json")) as f:
            pins.append(json.load(f))
    if not all(pins):  # an empty pin: setup builds from the original sources (docs/release.md "Disk space")
        return "27", "35"
    # The free disk: also the game with its download (up to 2 GB), the other data (1.1 GB), the room setup keeps for the
    # packages' parts (1.3 GB).
    return (f"{sum(p['bytes'] for p in pins) / 1e9 + 0.53:.1f}",
            str(math.ceil(sum(p["unpacked"] for p in pins) / 1e9 + 4.4)))


SETUP_GB, DISK_GB = _setup_gb()

# Each language's page: its <title> and its search / share description (he.html is the Hebrew page).
META = {
    "en": ("Modern IAF: a flight sim of today's Israeli Air Force",
           "Fly the Israeli Air Force's fighter jets, the F-16D Barak, F-16I Sufa, F-15I Ra'am, F-15C Baz and F-35I Adir, in 3D "
           "cockpits over a full-scale Israel built from open data. Free and open source (GPL-3.0-or-later), for "
           "Linux, macOS and Windows."),
    "he": ("הזרוע הארוכה: סימולטור טיסה של חיל האוויר של היום",
           "טסים במטוסי הקרב של חיל האוויר, ברק (F-16D), סופה (F-16I), רעם (F-15I), בז (F-15C) ואדיר (F-35I), בתאי טייס "
           "תלת־ממדיים מעל ישראל בקנה מידה מלא. "
           "חינמי ובקוד פתוח (\u2066GPL-3.0-or-later\u2069), ל־Linux, ל־macOS ול־Windows."),
}

HERO = {
    "sub_en": "A flight sim of today's Israeli Air Force",
    "sub_he": "סימולטור טיסה של חיל האוויר של היום",
    "text": [
        (
            "Fly all of the Israeli Air Force's fighter jets: the F-16D Barak, the F-16I Sufa, the F-15I Ra'am, the "
            "F-35I Adir and the F-15C Baz. Take off from their home bases, in 3D cockpits, over Israel built at "
            "full scale from open data: train, then scramble against a live enemy. In English and in Hebrew.",
            "טסים בכל מטוסי הקרב של חיל האוויר: ברק (F-\u206016D), סופה (F-\u206016I), רעם (F-\u206015I), אדיר (F-\u206035I) ובז "
            "(F-\u206015C). ממריאים מבסיסי הבית שלהם, בתאי טייס תלת־ממדיים, מעל ישראל הבנויה בקנה מידה מלא מנתונים "
            "פתוחים: מתאמנים, ואז יוצאים להזנקה מול אויב חי. בעברית ובאנגלית.",
        ),
    ],
    "asof_en": "Real renders from the sim, November and December 2026.",
    "asof_he": "צילומי מסך אמיתיים מהסימולטור, נובמבר ודצמבר 2026.",
    "fig": ("five_jets_dusk", "Hatzerim", "חצרים", "wide"),
}

# Each picture's description for people who cannot see it (the img's alt); the visible caption is short.
ALT = {
    "five_jets_dusk": ("All five jets in a row at dusk on the ramp at Hatzerim, left to right: F-16D Barak, F-16I Sufa, F-35I Adir, F-15I Ra'am and F-15C Baz.",
        "חמשת המטוסים בשורה על הרחבה בחצרים בשעת דמדומים, משמאל לימין: ברק (F-16D), סופה (F-16I), אדיר (F-35I), רעם (F-15I) ובז (F-15C)."),
    "four_ship_break": ("A four-ship of Adirs breaks over the Negev.",
        "רביעיית אדיר בשבירה מעל הנגב."),
    "adir_galilee": ("An Adir leads a Ra'am, a Baz, a Sufa and a Barak low over the Sea of Galilee, the Golan behind.",
        "אדיר מוביל רעם, בז, סופה וברק נמוך מעל הכנרת, והגולן ברקע."),
    "sufa_bombs": ("The Sufa releases a pair of Mk 84 bombs over the Negev.",
        "סופה משחררת זוג פצצות MK-84 מעל הנגב."),
    "barak_missile": ("The Barak fires an AIM-9 missile over the Jezreel Valley.",
        "ברק משגר טיל סיידוויינדר (AIM-9) מעל עמק יזרעאל."),
    "pair_runway": ("A pair of Sufas lined up on Ramon's runway.",
        "זוג סופה על המסלול ברמון."),
    "sufa_air_cockpit": ("The view from a Sufa's cockpit over Makhtesh Ramon, another Sufa ahead to the right.",
        "המבט מתא הטייס של סופה מעל מכתש רמון, וסופה נוספת מלפנים מימין."),
    "nvg": ("Night-vision goggles down on the approach to Hatzerim, the cockpit lit for the goggles.",
        "אמצעי ראיית לילה בגישה לחצרים, ותא הטייס מואר בתאורה המותאמת לראיית לילה."),
    "barak_air_cockpit": ("The view from a Barak's cockpit over the sea, Haifa Bay and Mount Carmel ahead and another Barak to the left.",
        "המבט מתא הטייס של ברק מעל הים, מפרץ חיפה והכרמל מלפנים וברק נוסף משמאל."),
    "adir_air_cockpit": ("The view from an Adir's cockpit along the Tel Aviv coast, another Adir ahead, the panoramic display below.",
        "המבט מתא הטייס של אדיר לאורך חוף תל אביב, אדיר נוסף מלפנים והתצוגה הפנורמית למטה."),
    "av_hud_lock": ("A target drone locked on the radar.",
        "מל\"ט מטרה נעול במכ\"ם."),
    "adir_av_sms": ("The stores window: the weapon bays' doors, the stations, the gun and the countermeasures.",
        "חלון החימוש: דלתות תאי החימוש, התחנות, התותח ואמצעי הנגד."),
    "adir_av_helmet": ("Looking right through the Adir's helmet display: another Adir over the sea, the coast up to Rosh Hanikra behind.",
        "מבט ימינה דרך תצוגת הקסדה של אדיר: אדיר נוסף מעל הים, ומאחוריו החוף עד ראש הנקרה."),
    "adir_av_twd": ("The threat warning display: three radars that see the jet and a missile warning from the DAS cameras.",
        "תצוגת ההתרעה מאיומים: שלושה מכ\"מים שרואים את המטוס והתרעת טיל ממצלמות ה־DAS."),
    "mig29": ("A MiG-29 over the Negev.",
        "מיג-29 מעל הנגב."),
    "eitam": ("The Eitam on its station.",
        "עיטם בעמדת הסיור שלו."),
    "adir_refuel": ("An Adir on the boom of the KC-46A Gideon, the air force's new tanker.",
        "אדיר בתדלוק אווירי ממטוס התדלוק החדש של חיל האוויר, גדעון (KC-46A)."),
    "refuel_hermon": ("Two Ra'am and two Barak refuel from the Re'em over the snowy Hermon at sunset.",
        "שני מטוסי רעם ושני מטוסי ברק בתדלוק אווירי ממטוס התדלוק ראם מעל החרמון המושלג בשקיעה."),
    "telaviv_ext": ("Tel Aviv's coast and towers, every building in the city.",
        "חוף תל אביב ומגדליה, כל בנייני העיר."),
    "haifa_ext": ("Haifa and the Carmel from over the bay.",
        "חיפה והכרמל מעל המפרץ."),
    "jerusalem_ext": ("A jet high over Jerusalem, the city's buildings below.",
        "מטוס מעל ירושלים, ובנייני העיר מתחתיו."),
    "rishon": ("Rishon LeZion from above: streets, buildings and fields.",
        "ראשון לציון מלמעלה: רחובות, בניינים ושדות."),
    "moon_jerusalem": ("Jerusalem at night under a half moon, from the cockpit: the night is as dark as the moon's real phase on the date.",
        "ירושלים בלילה תחת חצי ירח, מתא הטייס: חשכת הלילה לפי מופע הירח האמיתי בתאריך."),
    "moon_dusk": ("A crescent moon at dusk over the coast.",
        "ירח חרמש בשעת דמדומים מעל החוף."),
    "hatzerim_raam": ("A Ra'am banks low over Hatzerim air base in the late afternoon sun: the runway, the taxiways and the "
        "rows of sunshades below, the Negev behind.",
        "רעם בפנייה נמוכה מעל בסיס חצרים באור אחר הצהריים: המסלול, מסלולי ההסעה ושורות סככות הצל מתחתיו, הנגב ברקע."),
    "ramatdavid_barak": ("A Barak banks over Ramat David air base in the morning sun: a runway and a row of hardened shelters "
        "below, Mount Carmel and the sea behind.",
        "ברק בפנייה מעל בסיס רמת דוד באור הבוקר: מסלול ושורת דת\"קים מתחתיו, הכרמל והים ברקע."),
    "telnof_baz": ("A Baz banks over Tel Nof air base in the afternoon: the two parallel runways and the taxiways below, the "
        "Judean hills behind.",
        "בז בפנייה מעל בסיס תל נוף אחר הצהריים: שני המסלולים המקבילים ומסלולי ההסעה מתחתיו, הרי יהודה ברקע."),
    "nevatim_adir": ("An Adir banks over Nevatim air base in the morning: hardened shelters, taxiways and the runways below, the "
        "hills of the Negev behind.",
        "אדיר בפנייה מעל בסיס נבטים בבוקר: דת\"קים, מסלולי הסעה והמסלולים מתחתיו, גבעות הנגב ברקע."),
    "ramon_sufa": ("A Sufa banks over Ramon air base in the late afternoon sun: the two parallel runways below, the Negev "
        "highlands behind.",
        "סופה בפנייה מעל בסיס רמון לפנות ערב: שני המסלולים המקבילים מתחתיה, הר הנגב ברקע."),
    "bases_ramon_shelter_day": ("Inside a shelter at Ramon: the Sufa under the dark steel arch and its hanging lamps.",
        "בתוך דת\"ק ברמון: סופה מתחת לקשת הפלדה הכהה ולמנורות התלויות."),
    "bases_ramon_shelter_night": ("A Ramon shelter at night, its door open and lit.",
        "דת\"ק ברמון בלילה, הדלת פתוחה ומוארת."),
    "bases_telnof_night": ("Tel Nof air base at night from the air, its runways and lights.",
        "בסיס תל נוף בלילה מהאוויר, המסלולים והאורות."),
    "hangar_f16i*": ("The Hangar: pick the jet.",
        "הדת\"ק: בחירת המטוס."),
    "missions*": ("The Missions screen: Scramble and each jet's training missions.",
        "מסך המשימות: הזנקה ומשימות האימון של כל מטוס."),
    "scramble*": ("The Scramble screen: the flight, the start, the date and the time.",
        "מסך ההזנקה: המבנה, ההתחלה, התאריך והשעה."),
    "map*": ("The briefing: the map, what the mission teaches and how to fly it.",
        "התדריך: המפה, מה לומדים במשימה ואיך מטיסים אותה."),
    "rack*": ("The Loadout screen.",
        "מסך החימוש."),
    "notebook*": ("The pilot's notebook open at its RADIO page: the base's frequencies and the calls to make.",
        "הבד\"ח של הטייס פתוח בדף הקשר: תדרי הבסיס והקריאות לשידור."),
    "radio_menu*": ("The radio menu: every call to the tower.",
        "תפריט הקשר: כל הקריאות למגדל."),
    "debrief*": ("The debrief of a combat flight.",
        "התחקיר של טיסת קרב."),
    "pilot*": ("The pilot's logbook with the combat totals.",
        "ספר הטיסות של הטייס עם סיכום הקרבות."),
    "stats*": ("More stats: every combat flight's kills, weapons and losses.",
        "סטטיסטיקה מפורטת: ההפלות, החימוש והמטוסים שאבדו בכל טיסות הקרב."),
    "baz_night_climb": ("An F-15C Baz climbs on full afterburner at night over the lights of Tel Aviv.",
        "בז מטפס במבער מלא בלילה מעל אורות תל אביב."),
    "barak_galilee": ("An F-16D Barak with fuel tanks and air-to-air missiles, seen from the left over the hills of the Lower Galilee.",
        "ברק עם מכלי דלק וטילי אוויר־אוויר, במבט משמאל מעל גבעות הגליל התחתון."),
    "baz_runway": ("An F-15C Baz seen from behind, stopped on a runway in a flat, dry landscape.",
        "בז במבט מאחור, עצור על מסלול בנוף שטוח ויבש."),
    "baz_cockpit": ("The view from a Baz's cockpit over the Upper Galilee, the snowy Hermon ahead and another Baz to the left.",
        "המבט מתא הטייס של בז מעל הגליל העליון, החרמון המושלג מלפנים ובז נוסף משמאל."),
    "raam_flares": ("An F-15I Ra'am and an F-15C Baz release flares over the Mediterranean at sunset.",
        "רעם ובז משחררים נורים מעל הים התיכון בשקיעה."),
    "baz_hud": ("The Baz's front panel in flight: the HUD with a target box in range, the radar, the upfront controller and the stores display.",
        "לוח המכשירים של בז בטיסה: HUD עם סמן מטרה בטווח, המכ\"ם, בקר המכשירים הקדמי ותצוגת החימוש."),
    "adir_night_camera": ("A moonless approach to Hatzerim through the Adir's helmet night camera: the runway lights in green, the panoramic display below.",
        "גישה לחצרים בלילה ללא ירח דרך מצלמת הלילה של הקסדה באדיר: אורות המסלול בירוק והתצוגה הפנורמית למטה."),
    "raam_cockpit": ("The view from a Ra'am's cockpit over the southern Arava in low evening light, another Ra'am ahead to the left.",
        "המבט מתא הטייס של רעם מעל דרום הערבה באור ערב נמוך, ורעם נוסף מלפנים משמאל."),
}

SECTIONS = [
    {
        "id": "f16i", "nav_en": "Sufa", "nav_he": "סופה", "en": "F-16I Sufa", "he": "סופה (F-16I)",
        "manual": "cover_sufa",
        "figs": [
            ("sufa_bombs", "Mk 84 release", "שחרור MK-84"),
            ("pair_runway", "Pair at Ramon", "זוג, רמון"),
            ("sufa_air_cockpit", "Makhtesh Ramon", "מכתש רמון"),
        ],
    },
    {
        "id": "f16d", "nav_en": "Barak", "nav_he": "ברק", "en": "F-16D Barak", "he": "ברק (F-16D)",
        "manual": "cover_barak",
        "figs": [
            ("barak_missile", "AIM-9", "AIM-9"),
            ("barak_air_cockpit", "Haifa Bay", "מפרץ חיפה"),
            ("barak_galilee", "Lower Galilee", "הגליל התחתון"),
        ],
    },
    {
        "id": "f35i", "nav_en": "Adir", "nav_he": "אדיר", "en": "F-35I Adir", "he": "אדיר (F-35I)",
        "manual": "cover_adir",
        "figs": [
            ("adir_galilee", "Sea of Galilee", "הכנרת"),
            ("four_ship_break", "Four-ship, the Negev", "רביעייה, הנגב"),
            ("adir_refuel", "KC-46A Gideon", "גדעון (KC-46A)"),
            ("adir_air_cockpit", "Tel Aviv", "תל אביב"),
            ("adir_av_helmet", "Rosh Hanikra", "ראש הנקרה"),
            ("adir_av_sms", "Stores window", "חלון החימוש"),
            ("adir_av_twd", "Threat warning", "התרעת איום"),
        ],
    },
    {
        "id": "f15i", "nav_en": "Ra'am", "nav_he": "רעם", "en": "F-15I Ra'am", "he": "רעם (F-15I)",
        "manual": "cover_raam",
        "figs": [
            ("refuel_hermon", "Re'em tanker, Mount Hermon", "תדלוק מראם, החרמון"),
            ("raam_flares", "The Mediterranean", "הים התיכון"),
            ("raam_cockpit", "The Arava", "הערבה"),
        ],
    },
    {
        "id": "f15c", "nav_en": "Baz", "nav_he": "בז", "en": "F-15C Baz", "he": "בז (F-15C)",
        "manual": "cover_baz",
        "figs": [
            ("baz_night_climb", "Night over Tel Aviv", "לילה מעל תל אביב"),
            ("baz_cockpit", "Mount Hermon", "הר חרמון"),
            ("baz_runway", "Tel Nof", "תל נוף"),
        ],
    },
    {
        "id": "combat", "nav_en": "Combat", "nav_he": "קרב", "en": "Scramble: a fight against a live enemy",
        "he": "הזנקה: קרב מול אויב חי",
        "text": [
            (
                "Scramble sends your flight, alone, as a pair or as a four-ship, against an enemy drawn at random: MiG-29s "
                "on patrol or called in from the north-east, attack drones, a convoy, or an S-300 battery with its radars, "
                "and more threats at a higher enemy skill. The flight starts in the air, on the runway or cold at its "
                "shelters, by day or at night. The Eitam, the air force's early-warning jet, gives the task by radio and "
                "answers your calls; the wingmen fly the fight with you and call what they see.",
                "בהזנקה המבנה, מטוס יחיד, זוג או רביעייה, יוצא מול אויב שנבחר באקראי: מטוסי מיג-29 בפטרול או כאלה "
                "שמגיעים מצפון-מזרח, מל\"טי תקיפה, שיירה או סוללת S-300 עם המכ\"מים שלה, ואיומים נוספים "
                "כשמיומנות האויב גבוהה יותר. ההתחלה באוויר, על המסלול או בחניה במטוס קר, ביום או בלילה. עיטם, "
                "מטוס ההתרעה המוקדמת של חיל האוויר, מוסר את המשימה בקשר ועונה לקריאות; אנשי המבנה נלחמים לצד הטייס ומדווחים מה הם רואים.",
            ),
        ],
        "figs": [
            ("mig29", "MiG-29", "מיג-29"),
            ("eitam", "Eitam", "עיטם"),
        ],
    },
    {
        "id": "avionics", "nav_en": "Avionics", "nav_he": "אוויוניקה", "en": "Avionics", "he": "אוויוניקה",
        "text": [
            (
                "Every jet's radar, displays, HUD and controls work, from the keyboard and from the clickable 3D "
                "cockpit. The F-16 layouts follow public F-16 manuals, the F-15s' public F-15 manuals, the Adir's public "
                "F-35 material.",
                "המכ\"ם, התצוגות, ה־HUD ובקרות התא של כל מטוס פועלים מהמקלדת ומתא הטייס התלת־ממדי, שאפשר ללחוץ על "
                "מתגיו. הפריסה של ה־F-16 נשענת על ספרי F-16 פומביים, של ה־F-15 על ספרי F-15 פומביים, ושל אדיר על "
                "חומר F-35 פומבי.",
            ),
        ],
        "list": [
            ("<b>Radar, air to air.</b> Search (RWS), track while scan (TWS), velocity search (VSR) and the "
             "close-combat ACM patterns. Set the scan width, the bars and the antenna elevation, move the cursor, "
             "then mark and lock a target.",
             "<b>מכ\"ם אוויר־אוויר.</b> חיפוש (RWS), מעקב תוך סריקה (TWS), חיפוש מהירות (VSR) ותבניות ACM לקרב "
             "קרוב. אפשר לקבוע את רוחב הסריקה, את פסי הסריקה ואת גובה האנטנה, להזיז את הסמן, ואז לסמן מטרה "
             "ולנעול עליה."),
            ("<b>Radar, air to ground.</b> In every jet but the Baz: a ground map drawn from the terrain, with expanded "
             "and sharpened (DBS) patches, freeze, moving ground targets (GMT) and ships (SEA). A point marked on the map becomes the "
             "target on the HUD.",
             "<b>מכ\"ם אוויר־קרקע.</b> בכל המטוסים מלבד בז: מפת קרקע (GM) המצוירת מפני השטח, עם הגדלה (EXP) וחידוד (DBS), הקפאה, "
             "מטרות קרקע נעות (GMT) וכלי שיט (SEA). נקודה שסומנה במפה נעשית המטרה ב־HUD."),
            ("<b>HUD.</b> Navigation, air-to-air and gun symbology and ILS approach lines; in every jet but the Baz also "
             "the pull-up warning and the bombs' impact point (CCIP).",
             "<b>HUD.</b> סימבולוגיה לניווט, לאוויר־אוויר ולתותח וקווי גישת ILS; בכל המטוסים מלבד בז גם "
             "התרעת משיכה למעלה ונקודת הפגיעה של הפצצות (CCIP)."),
            ("<b>F-35I Adir.</b> One panoramic display splits into windows, with five preset layouts: radar, the "
             "tactical situation display, stores with the weapon bays' doors, the targeting camera and the DAS "
             "cameras' picture. The helmet display carries the HUD symbology, the night camera and the DAS video, and "
             "the threat warning display shows the DAS missile warning.",
             "<b>אדיר (F-35I).</b> תצוגה פנורמית אחת מתפצלת לחלונות, עם חמש פריסות מוכנות: מכ\"ם, תצוגת המצב "
             "הטקטי, חימוש עם דלתות תאי הנשק, מצלמת הכוונה ותמונת מצלמות ה־DAS. תצוגת הקסדה נושאת את סימבולוגיית "
             "ה־HUD, את מצלמת הלילה ואת וידאו ה־DAS, ותצוגת התרעת האיום מציגה את התרעת הטילים של ה־DAS."),
            ("<b>F-16 multifunction displays.</b> Radar, the horizontal situation display with its map, stores, "
             "targeting pod and weapon pages; each display keeps three pages for every master mode.",
             "<b>תצוגות ה־MFD ב־F-16.</b> דפי מכ\"ם, מצב אופקי (HSD) עם מפה, חימוש (SMS), פוד ונשק; כל תצוגה שומרת "
             "שלושה דפים לכל מצב ראשי."),
            ("<b>Threat warning display.</b> Radars that see the jet appear by their direction, with marks "
             "for a lock and for a launch.",
             "<b>תצוגת התרעת האיום.</b> מכ\"מים שרואים את המטוס מוצגים לפי כיוונם, עם סימון לנעילה ולשיגור."),
        ],
        "figs": [
            ("av_hud_lock", "Radar lock", "נעילת מכ\"ם"),
            ("baz_hud", "Baz displays", "תצוגות הבז"),
        ],
    },
    {
        "id": "training", "nav_en": "Training", "nav_he": "אימון", "en": "Training and the screens",
        "he": "אימון והמסכים",
        "text": [
            (
                "Each jet has its own training course, from the first start-up to a full sortie: landings, navigation, "
                "formation, weapons and air combat. The logbook keeps every flight, and the combat flights' kills, hits and losses.",
                "לכל מטוס קורס אימון משלו, מההתנעה הראשונה ועד גיחה מלאה: נחיתות, ניווט, טיסת מבנה, חימוש וקרב "
                "אוויר. ספר הטיסות שומר כל טיסה, ובטיסות הקרב גם את ההפלות, הפגיעות והמטוסים שאבדו.",
            ),
        ],
        "figs": [
            ("hangar_f16i*", "Hangar", "הדת\"ק"),
            ("missions*", "Missions", "משימות"),
            ("scramble*", "Scramble", "הזנקה"),
            ("map*", "Briefing", "תדריך"),
            ("rack*", "Loadout", "חימוש"),
            ("notebook*", "Pilot's notebook", "הבד\"ח"),
            ("radio_menu*", "Radio menu", "תפריט קשר"),
            ("debrief*", "Debrief", "תחקיר"),
            ("pilot*", "Logbook", "ספר הטיסות"),
            ("stats*", "Combat stats", "סטטיסטיקת קרב"),
        ],
    },
    {
        "id": "night", "nav_en": "Night", "nav_he": "לילה", "en": "At night", "he": "בלילה",
        "figs": [
            ("nvg", "Night-vision goggles, Hatzerim", "אמצעי ראיית לילה, חצרים"),
            ("moon_jerusalem", "Jerusalem, the date's real moon", "ירושלים, ירח לפי התאריך"),
            ("moon_dusk", "Dusk on the coast", "דמדומים בחוף"),
            ("bases_ramon_shelter_night", "Ramon by night", "רמון בלילה"),
            ("bases_telnof_night", "Tel Nof", "תל נוף"),
            ("adir_night_camera", "Night camera, Hatzerim", "מצלמת לילה, חצרים"),
        ],
    },
    {
        "id": "country", "nav_en": "The country", "nav_he": "הארץ", "en": "Over the country", "he": "מעל הארץ",
        "figs": [
            ("telaviv_ext", "Tel Aviv", "תל אביב"),
            ("haifa_ext", "Haifa", "חיפה"),
            ("jerusalem_ext", "Jerusalem", "ירושלים"),
            ("rishon", "Rishon LeZion", "ראשון לציון"),
        ],
    },
    {
        "id": "bases", "nav_en": "Bases", "nav_he": "בסיסים", "en": "The air bases", "he": "בסיסי חיל האוויר",
        "text": [
            (
                "Ramon, Hatzerim, Nevatim, Ramat David and Tel Nof are filled in from satellite pictures and map data: "
                "hardened shelters, hangars, buildings, sunshades and the fence, with parked Sufas, Baraks and "
                "Adirs. At night the shelter doors show their lamps and the tall structures their red obstruction lights.",
                "רמון, חצרים, נבטים, רמת דוד ותל נוף מלאים לפי תצלומי לוויין ונתוני מפה: דת\"קים מוגנים, האנגרים, "
                "מבנים, סככות צל וגדר, עם מטוסי סופה, ברק ואדיר חונים. בלילה נראים בדלתות הדת\"קים מנורות, ובמבנים "
                "הגבוהים אורות הצבה אדומים.",
            ),
        ],
        "figs": [
            ("ramatdavid_barak", "Ramat David", "רמת דוד"),
            ("telnof_baz", "Tel Nof", "תל נוף"),
            ("hatzerim_raam", "Hatzerim", "חצרים"),
            ("nevatim_adir", "Nevatim", "נבטים"),
            ("ramon_sufa", "Ramon", "רמון"),
            ("bases_ramon_shelter_day", "Shelter, Ramon", "דת\"ק, רמון"),
        ],
    },
]

CREDITS = (
    "Built on open data and openly licensed models, sounds and fonts; the full credits are on the sim's "
    "Attributions screen.",
    "בנוי על נתונים פתוחים ועל דגמים, צלילים וגופנים ברישיון פתוח; הפירוט המלא נמצא במסך \"קרדיטים ורישיונות\" של הסימולטור.",
)
AUTHOR = ('Made by <a href="https://github.com/assapir">Assaf Sapir</a> · Twitter: <a href="https://twitter.com/meijin007">@meijin007</a>',
          'נוצר על ידי <a href="https://github.com/assapir">אסף ספיר</a> · Twitter: <a href="https://twitter.com/meijin007">@meijin007</a>')


# The Download section, last: Modern IAF's nightly build per system (the release's assets, docs/release.md),
# a table row per system.
_PDF = "https://github.com/assapir/iaf-reborn/blob/main/modern-iaf/manuals/pdf/"
_DL = "https://github.com/assapir/iaf-reborn/releases/download/nightly/"
DOWNLOADS = {
    "id": "download", "nav_en": "Download", "nav_he": "הורדה", "en": "Download", "he": "הורדה",
    "text": [
        (
            "Free and <a href=\"https://github.com/assapir/iaf-reborn\">open source</a> (GPL-3.0-or-later). The nightly build for Linux, "
            "macOS 14 or later on Apple silicon and Windows: unpack it and start the game; its setup wizard builds the "
            f"data on the first start and downloads the open map data, about {SETUP_GB} GB. The programs are unsigned: on "
            "macOS open the app once, then choose Open Anyway in System Settings, Privacy &amp; Security; on Windows choose "
            "More info, then Run anyway.",
            "חינמי ו<a href=\"https://github.com/assapir/iaf-reborn\">בקוד פתוח</a> (\u2066GPL-3.0-or-later\u2069). הגרסה הלילית ל־Linux, ל־macOS 14 "
            "ומעלה על מעבדי Apple ול־Windows: מחלצים את הקובץ ומפעילים את המשחק; אשף ההתקנה בונה את הנתונים בהפעלה "
            f"הראשונה ומוריד את נתוני המפה הפתוחים, כ־\u2066{SETUP_GB} GB\u2069. התוכנות אינן חתומות: "
            "ב־macOS פותחים את היישום פעם אחת, ואז בוחרים Open Anyway תחת \u2066System Settings, Privacy &amp; Security\u2069; "
            "ב־Windows בוחרים More info ואז Run anyway.",
        ),
    ],
    # The table: per system its build (the release's asset; build.py reads its size from the release) and the machine it is tested on
    # (docs/release.md "Tested on"), each machine as parts (CPU, graphics, memory, OS) in en and he.
    "head": (("System", "Download", "Tested on"), ("מערכת הפעלה", "הורדה", "נבדק על")),
    "stem": "modern-iaf",
    "systems": [
        ("Linux", "linux-x86_64.tar.gz",
         ("A laptop: Intel Core i7-1185G7", "Intel Iris Xe graphics", "32 GB of memory", "Arch Linux"),
         ("מחשב נייד: Intel Core i7-1185G7", "גרפיקה Intel Iris Xe", "זיכרון \u206632 GB\u2069", "Arch Linux")),
        ("macOS", "macos-arm64.dmg",
         ("Apple M4 Pro", "48 GB of memory", "macOS 27"),
         ("Apple M4 Pro", "זיכרון \u206648 GB\u2069", "macOS 27")),
        ("Windows", "windows-x86_64.zip",
         ("Intel Core i5-6600K", "NVIDIA GeForce GTX 1070", "16 GB of memory", "Windows 11 Pro"),
         ("Intel Core i5-6600K", "NVIDIA GeForce GTX 1070", "זיכרון \u206616 GB\u2069", "Windows 11 Pro")),
    ],
    "after": (f"It draws with Vulkan, Direct3D 12 or Metal. Disk: {DISK_GB} GB free.",
              f"המשחק משתמש ב־Vulkan, ב־Direct3D 12 או ב־Metal. דיסק: \u2066{DISK_GB} GB\u2069 פנויים."),
    "url": _DL,
    # The links under the table: (url, en, he); a pair of urls is (the English page's, the Hebrew page's).
    "links": [("https://github.com/assapir/iaf-reborn/releases/tag/nightly", "The release page and its notes",
               "דף הגרסה וההערות שלה"),
              ((_PDF + "game-manual.pdf", _PDF + "game-manual-he.pdf"), "The game manual in English (PDF)",
               "מדריך המשחק בעברית (PDF)"),
              ((_PDF + "game-manual-he.pdf", _PDF + "game-manual.pdf"), "The game manual in Hebrew (PDF)",
               "מדריך המשחק באנגלית (PDF)")],
    "manuals": ("Each jet's flight manual, in English, is in that jet's section.",
                "ספר הטיסה של כל מטוס, באנגלית, נמצא בחלק של המטוס."),
}


# Each jet's flight manual, by its cover: the card in the jet's section.
_MANUALS = {
    cover: (_PDF + pdf, en, he, "Flight manual, PDF", "ספר טיסה, PDF", cover) for cover, pdf, en, he in (
        ("cover_sufa", "f16i-sufa-flight-manual.pdf", "F-16I Sufa", "סופה (F-16I)"),
        ("cover_barak", "f16d-barak-flight-manual.pdf", "F-16D Barak", "ברק (F-16D)"),
        ("cover_raam", "f15i-raam-flight-manual.pdf", "F-15I Ra'am", "רעם (F-15I)"),
        ("cover_baz", "f15c-baz-flight-manual.pdf", "F-15C Baz", "בז (F-15C)"),
        ("cover_adir", "f35i-adir-flight-manual.pdf", "F-35I Adir", "אדיר (F-35I)"),
    )
}
for _s in SECTIONS:
    if "manual" in _s:
        _s["card"] = _MANUALS[_s["manual"]]

# The privacy page (modern-iaf/docs/telemetry-plan.md §7.1): privacy/index.html and privacy/he.html, served at
# privacy.moderniaf.fly. Each part: (heading_en, text_en, heading_he, text_he); the first has no heading.
_MAIL = '<a href="mailto:privacy@moderniaf.fly">privacy@moderniaf.fly</a>'
PRIVACY = {
    "meta": {"en": ("Privacy: Modern IAF", "What Modern IAF's usage data and crash reports send, why, and how to turn "
                    "them off or delete them."),
             "he": ("מדיניות פרטיות: הזרוע הארוכה", "מה נשלח בנתוני השימוש ובדוחות הקריסה של הזרוע הארוכה, למה, ואיך מכבים "
                    "אותם או מוחקים אותם.")},
    "title": ("Privacy", "מדיניות פרטיות"),
    "parts": [
        ("", f"Modern IAF is a free game. The project behind it is Modern IAF (contact: {_MAIL}).",
         "", f"הזרוע הארוכה (Modern IAF) הוא משחק חינמי. הפרויקט שמאחוריו הוא Modern IAF (פנייה: {_MAIL})."),
        ("What the game sends",
         "If you allow it, the game sends usage data to the project's server at t.moderniaf.fly, and, if you allow that "
         "too, crash reports: your system's type (operating system and version, processor cores, memory, graphics card "
         "model, driver and memory, your monitors' sizes and refresh rates), the game's exact version, your language, "
         "the settings each flight ran with, which screens and missions you use, the results of missions and campaign "
         "days, how fast the game runs (frames per second), free disk space, setup steps, their times and failures, "
         "download sizes and speeds, the time of each event to the minute in UTC, and, in a crash "
         "report, where the game crashed or froze, and for a freeze what it was loading, its last slow frames, the game "
         "window's size and the game's call stack. When a training lesson ends without a pass, the reason is sent too: the "
         "rule or graded item that failed it (for example, taxiing without clearance, or the jet lost), or that you left it. Each install "
         "has a random id, made on your computer and renewed every 13 months.",
         "מה המשחק שולח",
         "באישור, המשחק שולח נתוני שימוש לשרת הפרויקט בכתובת t.moderniaf.fly, ובאישור נוסף גם דוחות קריסה: סוג "
         "המערכת (מערכת ההפעלה והגרסה שלה, מספר ליבות המעבד, הזיכרון, הדגם, מנהל ההתקן והזיכרון של כרטיס המסך, הגודל "
         "וקצב הרענון של כל מסך), הגרסה המדויקת של המשחק, השפה, ההגדרות שבהן נערכה כל טיסה, המסכים והמשימות שנפתחו, "
         "תוצאות המשימות וימי המערכה, מהירות המשחק (תמונות לשנייה), השטח הפנוי בדיסק, שלבי ההתקנה, משכם וכשלים בהם, "
         "גודל ההורדות ומהירותן, השעה של כל אירוע ברמת הדקה לפי UTC, ובדוח "
         "קריסה, המקום שבו המשחק קרס או נתקע, ובהיתקעות גם מה נטען, התמונות האיטיות האחרונות, גודל חלון "
         "המשחק ומחסנית הקריאות של המשחק. כשתרגול מסתיים בלי ציון עובר, נשלחת גם הסיבה: הכלל או הסעיף שהכשיל אותו "
         "(למשל, הסעה ללא אישור או אובדן המטוס), או יציאה לפני הסוף. לכל התקנה יש מזהה אקראי, שנוצר במחשב ומתחדש כל 13 חודשים."),
        ("What it never sends",
         "Your name, your pilot's name, your email, file paths, serial numbers, keystrokes, your country, your time "
         "zone or anything else that names you. The server does not store your IP address.",
         "מה הוא לעולם לא שולח",
         "שם, שם הטייס, כתובת דוא\"ל, נתיבי קבצים, מספרים סידוריים, הקשות מקלדת, מדינה, אזור זמן או כל פרט אחר "
         "שמזהה אדם. השרת לא שומר את כתובת ה־IP."),
        ("Why",
         "To fix crashes and slow frames, and to see what to improve. Nothing is sold or shared, and the data is used "
         "for nothing else.",
         "למה",
         "כדי לתקן קריסות והאטות, ולדעת מה לשפר. הנתונים לא נמכרים ולא מועברים לאף גורם, ולא משמשים לשום מטרה אחרת."),
        ("Your choice",
         "The game asks you once, the first time you run it. Sending is your choice; the game works the same either "
         "way. Change it in Settings, General, <strong>Usage data</strong> and <strong>Crash reports</strong>. "
         "<strong>Show what is sent</strong> there shows the data before it leaves your computer.",
         "הבחירה",
         "המשחק שואל פעם אחת, בהפעלה הראשונה. השליחה היא בחירה, והמשחק פועל אותו דבר בכל מקרה. אפשר לשנות אותה "
         "בהגדרות, כללי, <strong>נתוני שימוש</strong> ו<strong>דוחות קריסה</strong>. <strong>הצגת הנתונים "
         "הנשלחים</strong> באותו מקום מציגה את הנתונים לפני שהם יוצאים מהמחשב."),
        ("Your rights",
         "You may ask to see the data stored under your install's id, and to have it corrected or deleted.",
         "הזכויות",
         "אפשר לבקש לעיין בנתונים שנשמרו תחת מזהה ההתקנה, ולבקש לתקן אותם או למחוק אותם."),
        ("Deleting",
         "<strong>Delete my data</strong> in the same place deletes everything stored under your install's id. Or "
         "write to the contact above.",
         "מחיקה",
         "<strong>מחיקת הנתונים שלי</strong> באותו מקום מוחקת את כל מה שנשמר תחת מזהה ההתקנה. אפשר גם לכתוב לכתובת "
         "הפנייה שלמעלה."),
        ("How long",
         "Raw data 90 days (crash reports 180 days), then only counts with no id.",
         "לכמה זמן",
         "נתונים גולמיים נשמרים 90 יום (דוחות קריסה 180 יום), ואחר כך נשארות רק ספירות, ללא מזהה."),
        ("Who",
         "The project's maintainer. The server runs on Cloudflare.",
         "מי",
         "מתחזק הפרויקט. השרת פועל ב־Cloudflare."),
        ("Other connections",
         "The game also checks for a newer version on start (Settings, General, <strong>Updates on start</strong>), "
         "setup downloads free map, terrain and model data from the project's storage at data.moderniaf.fly (on "
         "Cloudflare) or from their sources, and the crash page's GitHub button "
         "opens an issue you write and send yourself. None of these send usage data or crash reports. This website "
         "counts its page visits with Cloudflare Web Analytics, which uses no cookies.",
         "חיבורים אחרים",
         "בהפעלה המשחק בודק גם אם יש גרסה חדשה יותר (הגדרות, כללי, <strong>עדכונים בהפעלה</strong>), ההתקנה מורידה "
         "נתוני מפות, פני שטח ודגמים חינמיים מהאחסון של הפרויקט בכתובת data.moderniaf.fly (ב־Cloudflare) או "
         "מהמקורות שלהם, וכפתור GitHub בדף הקריסה פותח דיווח שנכתב ונשלח ידנית. "
         "אף אחד מאלה לא שולח נתוני שימוש או דוחות קריסה. האתר הזה סופר את הביקורים בדפיו בעזרת Cloudflare Web "
         "Analytics, ללא עוגיות."),
    ],
}
