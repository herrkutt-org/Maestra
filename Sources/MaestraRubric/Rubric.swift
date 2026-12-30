/// The four score levels. The bands come from the product owner's brief.
public enum Level: String, Codable, CaseIterable, Sendable {
    case distinguished, proficient, developing, priority

    public var title: String {
        switch self {
        case .distinguished: return "Distinguished"
        case .proficient: return "Proficient"
        case .developing: return "Developing"
        case .priority: return "Priority for improvement"
        }
    }

    public var range: String {
        switch self {
        case .distinguished: return "90–100%"
        case .proficient: return "80–89%"
        case .developing: return "70–79%"
        case .priority: return "Below 70%"
        }
    }

    /// The figure used when averaging: the middle of each band. "Below 70" has no natural middle, so 60 is a convention.
    public var points: Double {
        switch self {
        case .distinguished: return 95
        case .proficient: return 85
        case .developing: return 75
        case .priority: return 60
        }
    }

    public init(percent: Double) {
        switch percent {
        case 90...: self = .distinguished
        case 80..<90: self = .proficient
        case 70..<80: self = .developing
        default: self = .priority
        }
    }
}

/// Something that was read and that informed the rubric. Listing it does not imply endorsement.
public struct Source: Identifiable, Sendable {
    public let id: String
    public let short: String
    public let full: String
    public let link: String
}

/// One thing to score.
public struct Competency: Identifiable, Sendable {
    /// Saved with every assessment, so never change or reuse a value.
    public enum ID: String, Codable, CaseIterable, Sendable {
        case beat, tempo, independence, expression, dynamics, preparation, cueing, posture, economy, eyeContact, phrasing, face
    }

    public let id: ID
    public let title: String
    public let weight: Int
    public let lookFor: String
    let descriptions: [String]
    /// How well supported the descriptions are, in plain words.
    public let basis: String
    public let sources: [String]

    public func description(of level: Level) -> String { descriptions[Level.allCases.firstIndex(of: level)!] }
}

/// The conducting technique rubric. The descriptions are Maestra's own wording, informed by the sources named.
public enum Rubric {
    /// Increase when a description or weight changes, so older assessments can be told apart.
    public static let version = 1

    public static func category(_ id: Competency.ID) -> Competency { categories.first { $0.id == id }! }
    public static func source(_ id: String) -> Source? { sources.first { $0.id == id } }

    public static let categories: [Competency] = [
        Competency(id: .beat, title: "Beat clarity and ictus", weight: 12,
                 lookFor: "Could a player who looks up at any moment tell exactly where the beat is, and which beat of the bar it is?",
                 descriptions: [
                    "Every beat has a definite point, the downbeat is unmistakable, and the pattern reads at a glance throughout.",
                    "Beats and pattern are clear most of the time. A few are blurred without causing doubt.",
                    "The pattern is recognisable, but the point of the beat or the downbeat is often vague.",
                    "Players would often have to guess where the beat is or which beat it is.",
                 ],
                 basis: "Well supported: both published rubrics score pattern accuracy, and conducting texts agree that the downbeat must be clear.",
                 sources: ["plu", "oru", "hannaweir"]),
        Competency(id: .tempo, title: "Tempo and rhythmic precision", weight: 12,
                 lookFor: "Is the pulse steady where it should be, and are changes of tempo deliberate and easy to follow?",
                 descriptions: [
                    "The pulse is secure throughout, and every change of tempo is clearly intended and easy to follow.",
                    "The pulse is steady most of the time, with small drifts that recover quickly.",
                    "The pulse is steady in places but rushes, drags or changes unclearly in others.",
                    "The pulse is unsteady for much of the video, or changes of tempo would be hard to follow.",
                 ],
                 basis: "Well supported: a published rubric scores an even, steady tempo, and controlled tempo change is a listed skill for conducting courses.",
                 sources: ["oru", "hannaweir"]),
        Competency(id: .independence, title: "Non-dominant hand independence", weight: 10,
                 lookFor: "Does the other hand say something the baton hand isn't already saying? Resting is fine, and so is deliberate mirroring.",
                 descriptions: [
                    "The hand adds its own information, such as shape, cues or balance, whenever it is used, and mirrors only on purpose.",
                    "The hand is useful and separate most of the time, with some unplanned mirroring.",
                    "The hand mostly mirrors the beat, with independent moments beginning to appear.",
                    "The hand almost always repeats the beat, or isn't used where it was needed.",
                 ],
                 basis: "Well supported: a published rubric runs from only mirroring to independence, and most conducting texts warn against overusing mirroring.",
                 sources: ["plu", "hannaweir", "fuchs"]),
        Competency(id: .expression, title: "Expressive and lyrical gestures", weight: 10,
                 lookFor: "With the sound off, would the character of the music still be visible?",
                 descriptions: [
                    "The quality of movement matches the character of the music throughout, including its lyrical lines.",
                    "The character is visible most of the time, with some neutral stretches.",
                    "Some expressive moments, but much of the gesture only keeps time.",
                    "The gesture looks much the same whatever the music is doing.",
                 ],
                 basis: "Supported: a published rubric scores expression, and a study found that expressive conducting raised viewers' ratings of an ensemble.",
                 sources: ["plu", "morrison"]),
        Competency(id: .dynamics, title: "Dynamics and articulation", weight: 8,
                 lookFor: "Do the size and style of the beat change with loud and soft, and with legato and staccato?",
                 descriptions: [
                    "Size and style of gesture match the dynamics and articulation throughout, including sudden changes.",
                    "They match most of the time. Some contrasts could be stronger.",
                    "Some contrast is visible, but many changes in the music aren't shown.",
                    "Size and style barely change, or contradict the music.",
                 ],
                 basis: "Well supported: both published rubrics score this, one of them by whether the pattern's size suits the dynamic.",
                 sources: ["oru", "plu", "hannaweir"]),
        Competency(id: .preparation, title: "Preparatory gestures and breathing", weight: 8,
                 lookFor: "Before each start, do the breath and preparatory beat already show the tempo, dynamic and style?",
                 descriptions: [
                    "Every start is prepared by a gesture and breath that show tempo, dynamic and style.",
                    "Most starts are fully prepared. One or two miss the dynamic or style.",
                    "Preparations are present but often show only the tempo, or come without a breath.",
                    "Starts are often unprepared, or the preparation would mislead the players.",
                 ],
                 basis: "Well supported: both published rubrics score this, and conducting texts agree that the beat before an entry must be given.",
                 sources: ["oru", "plu", "hannaweir", "whitwell"]),
        Competency(id: .cueing, title: "Cueing and releases", weight: 8,
                 lookFor: "Are important entrances prepared a beat ahead, and is the end of each sound unmistakable?",
                 descriptions: [
                    "Important cues are prepared and well timed, and releases are clear and in the style of the music.",
                    "Most cues and releases are clear. A few are late or unprepared.",
                    "Some are clear, but others are missing, late or hard to read.",
                    "Cues are rarely given, or releases leave players unsure when to stop.",
                 ],
                 basis: "Well supported: both published rubrics score releases, one scores entrances, and conducting texts agree that cues and releases need preparing.",
                 sources: ["oru", "plu", "hannaweir"]),
        Competency(id: .posture, title: "Posture and physical alignment", weight: 6,
                 lookFor: "Is the body tall, balanced and free, with relaxed shoulders, neck and wrists?",
                 descriptions: [
                    "Balanced and tall, with no visible tension, throughout.",
                    "Balanced most of the time, with brief tension or leaning.",
                    "Recurring tension, raised shoulders, leaning or swaying.",
                    "Tension or poor balance restricts the gesture for much of the video.",
                 ],
                 basis: "Supported by textbooks: a relaxed, centred stance is the usual starting point. They differ on details such as arm height, and bodies differ too.",
                 sources: ["hannaweir", "plu"]),
        Competency(id: .economy, title: "Economy of motion", weight: 6,
                 lookFor: "Does every movement tell the players something? Large gestures are fine when the music asks for them.",
                 descriptions: [
                    "Movement is purposeful throughout. Nothing distracts from the beat or the music.",
                    "Mostly purposeful, with occasional extra movement.",
                    "Extra loops, bouncing or swaying regularly compete with the message.",
                    "Unneeded movement often hides the beat.",
                 ],
                 basis: "Lighter support: some textbooks advise against excess motion, but neither published rubric scores it. The levels are Maestra's own.",
                 sources: ["hannaweir"]),
        Competency(id: .eyeContact, title: "Eye contact and engagement", weight: 5,
                 lookFor: "Is the conductor looking up at the players, above all at entrances and changes?",
                 descriptions: [
                    "Eyes are up almost throughout and connect with players at the moments that matter.",
                    "Eyes are up most of the time, with short looks at the score.",
                    "Eyes are up at times, but the score takes too much attention.",
                    "Eyes are rarely up.",
                 ],
                 basis: "Well supported: a published rubric scores it, and texts recommend it for cues. Choose \"Can't tell\" if the face is too small to see.",
                 sources: ["plu", "hannaweir"]),
        Competency(id: .phrasing, title: "Musical interpretation and phrasing", weight: 10,
                 lookFor: "Can you see where each phrase is going, and where it arrives?",
                 descriptions: [
                    "A clear interpretation shapes every phrase, with direction and arrival points visible.",
                    "Most phrases have visible direction. Some are only counted.",
                    "Some phrases are shaped, but direction is often lost.",
                    "The gesture moves bar by bar with little sense of phrase.",
                 ],
                 basis: "Supported: a published rubric includes phrase direction. Interpretation is personal, so treat this as a considered opinion.",
                 sources: ["plu", "fleming"]),
        Competency(id: .face, title: "Facial expression and communication", weight: 5,
                 lookFor: "Does the face support the character of the music?",
                 descriptions: [
                    "The face reflects the character of the music throughout and invites the players in.",
                    "The face supports the music most of the time.",
                    "The face is often neutral, or shows concentration more than music.",
                    "The face is blank or contradicts the music for most of the video.",
                 ],
                 basis: "Lighter support: research links facial expression to how expressive conducting looks, but neither published rubric scores it. The levels are Maestra's own.",
                 sources: ["kumar"]),
    ]

    public static let sources: [Source] = [
        Source(id: "plu", short: "Pacific Lutheran University rubric",
               full: "Pacific Lutheran University. Junior BME Assessment Jury Rubric: Instrumental Conducting. Revised spring 2021. Undergraduate.",
               link: "https://www.plu.edu/music/wp-content/uploads/sites/465/2021/05/junior-assessment-jury-rubric-bme-instrumental-conducting.pdf"),
        Source(id: "oru", short: "Oral Roberts University rubric",
               full: "Oral Roberts University. Conducting MUS 333, Music Department Rubric 2.6. Undergraduate.",
               link: "https://oru.edu/pdfs/current-students/my-academics/schools/coe/accreditation/resources/ipas-handbook-2nd-edition/MUS%205%20-%202.6%20Conducting%2009.pdf"),
        Source(id: "hannaweir", short: "Hanna-Weir's review of conducting texts",
               full: "Hanna-Weir, S. (2013). Developing a Personal Pedagogy of Conducting. DMA dissertation, University of Maryland. Compares conducting texts, including Green, Rudolf, Labuta, and Hunsberger and Ernst, and course materials from 22 teachers.",
               link: "https://drum.lib.umd.edu/bitstream/1903/14085/1/HannaWeir_umd_0117E_14176.pdf"),
        Source(id: "morrison", short: "Morrison and colleagues, 2014",
               full: "Morrison, S. J., Price, H. E., Smedley, E. M., & Meals, C. D. (2014). Conductor gestures influence evaluations of ensemble performance. Frontiers in Psychology, 5, 806.",
               link: "https://doi.org/10.3389/fpsyg.2014.00806"),
        Source(id: "kumar", short: "Kumar and Morrison, 2016",
               full: "Kumar, A. B., & Morrison, S. J. (2016). The conductor as visual guide: Gesture and perception of musical content. Frontiers in Psychology, 7, 1049. Used here for its summary of earlier research on facial expression.",
               link: "https://doi.org/10.3389/fpsyg.2016.01049"),
        Source(id: "fuchs", short: "Fuchs, The Instrumentalist, 2015",
               full: "Fuchs, C. (2015, January). Left Hand Independence. The Instrumentalist.",
               link: "https://theinstrumentalist.com/january-2015/left-hand-independence/"),
        Source(id: "whitwell", short: "Whitwell, Midwest Clinic, 2006",
               full: "Whitwell, J. L. (2006). Conducting and Teaching: We Must Excel at Both. Midwest Clinic handout.",
               link: "https://www.midwestclinic.org/user_files_1/pdfs/clinicianmaterials/2006/john_whitwell.pdf"),
        Source(id: "fleming", short: "Fleming and Rudy handout",
               full: "Fleming, K., & Rudy, H. Incorporating Artistry in Beginning Conducting Courses. Handout, University of Illinois Urbana-Champaign.",
               link: "https://music.osu.edu/sites/default/files/2024-04/Incorporating%20Artistry%20in%20Beginning%20Conducting%20Courses%20Handout%20%28Fleming%20Rudy%29.pdf"),
    ]
}
