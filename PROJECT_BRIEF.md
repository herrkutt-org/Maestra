# Project brief

> The product owner's original brief (it has no section 15). This repository is public, so the first user's name has
> been replaced; otherwise the wording is unchanged. Later decisions live in
> `ARCHITECTURE.md` and `ROADMAP.md`; where they differ from this file, they win.

MASTER PROJECT PROMPT — MAESTRA
GithubRepo Link: https://github.com/drehelm/Maestra
1. Project overview

I want to develop a sophisticated AI-powered iPhone application called Maestra, designed to analyze, evaluate and improve the conducting and rehearsal techniques of music educators and ensemble conductors.

Think of it as a combination of a graduate-level conducting professor, a professional sports motion-analysis application and Apple Fitness.

The application will use computer vision, audio analysis and artificial intelligence to provide meaningful, evidence-based feedback on conducting technique.

We will develop this application iteratively, testing each version before progressing to the next.

2. Primary user

Our initial user is an experienced music educator.

* Profession: Senior high school music teacher and band conductor.
* Primary ensembles: Concert bands and wind ensembles.
* Assessment standard: Graduate-level instrumental conducting pedagogy.
* Primary device: iPhone.
* Initial purpose: Personal professional development.
* Potential future purpose: Commercial application for music educators, conducting students and university conducting programs.

Design the application around the conductor’s actual teaching environment while maintaining the flexibility to expand in the future.

3. Branding and visual identity

Application name: Maestra

Suggested tagline: See your conducting. Shape your sound.

The design should feel premium, sophisticated, elegant and academically credible.

Colour palette

Element	Colour
Primary background	Midnight navy #091326
Secondary background	Deep navy #16243D
Primary accent	Champagne gold #FCCE82
Primary text	Soft white #F5F7FA
Secondary text	Slate blue #B5C7E3
Excellent performance	Emerald green
Proficient performance	Gold
Developing performance	Orange
Priority improvement	Red

Design principles

* Apple-inspired interface.
* Elegant serif typography for headings.
* Clean, readable sans-serif typography for data.
* Subtle musical and conducting-inspired graphics.
* Smooth, purposeful animations.
* Rounded cards and generous spacing.
* Professional data visualization.
* Accessible colour coding accompanied by text labels.
* Dark mode as the primary experience.
* Minimal visual clutter.

Avoid generic-looking AI dashboards, excessive gradients and cartoonish graphics.

4. Core user experience

The conductor should be able to:

1. Open Maestra.
2. Select a conducting or rehearsal assessment.
3. Select the ensemble type.
4. Enter information about the repertoire.
5. Position her iPhone using an interactive setup guide.
6. Record herself conducting or import an existing video.
7. Submit the recording for analysis.
8. Receive a detailed, colour-coded assessment.
9. Review timestamped observations and video playback.
10. Receive personalized corrective exercises.
11. Track her development over time.
12. Repeat an assessment and compare results.

5. Academic assessment framework

Research and develop a defensible assessment framework informed by established instrumental conducting pedagogy and graduate-level university conducting programs.

Investigate publicly available conducting curricula and assessment rubrics from reputable music institutions, including:

* Eastman School of Music
* University of Michigan
* Northwestern University
* Indiana University Jacobs School of Music
* University of North Texas
* University of British Columbia
* University of Toronto
* Other recognized wind conducting programs

Investigate established conducting literature, including works by Elizabeth Green, Max Rudolf, H. Robert Reynolds, Eugene Corporon and other respected conducting pedagogues.

Verify sources and provide citations. Do not invent academic standards, references or institutional endorsements.

The following is our proposed starting rubric, subject to academic research and refinement.

Conducting technique assessment

Category	Weight
Beat clarity and ictus	12%
Tempo and rhythmic precision	12%
Non-dominant hand independence	10%
Expressive and lyrical gestures	10%
Dynamics and articulation	8%
Preparatory gestures and breathing	8%
Cueing and releases	8%
Posture and physical alignment	6%
Economy of motion	6%
Eye contact and engagement	5%
Musical interpretation and phrasing	10%
Facial expression and communication	5%
Total	100%

Additional competencies to investigate include:

* Baton technique and grip
* Conducting plane consistency
* Rebound quality
* Wrist flexibility
* Shoulder tension
* Conducting pattern readability
* Gesture proportionality
* Subdivision
* Fermata preparation and release
* Tempo transitions
* Rubato
* Independence of upper-body movements
* Communication of musical character
* Breath management for wind players
* Anticipatory communication
* Ensemble awareness
* Score familiarity
* Balance between technical and expressive gestures

Allow configuration for right-handed and left-handed conductors, with or without a baton.

6. Rehearsal technique assessment

Develop a separate assessment mode for evaluating the conductor’s effectiveness as a music educator and rehearsal leader.

Category	Weight
Identification of musical problems	15%
Effectiveness of corrective strategies	15%
Clarity of verbal instructions	10%
Rehearsal pacing	10%
Playing versus talking time	10%
Listening and diagnostic accuracy	10%
Positive reinforcement and rapport	10%
Musical demonstration	5%
Efficiency of transitions	5%
Evidence of ensemble improvement	10%
Total	100%

Generate useful rehearsal statistics, including:

* Total rehearsal duration
* Ensemble playing time
* Conductor speaking time
* Silence and transition time
* Average instructional duration
* Frequency of interruptions
* Number of repetitions
* Frequency of positive reinforcement
* Specificity of corrections
* Time spent on individual sections
* Audible changes following corrections

Recognize that appropriate rehearsal strategies vary depending on student ability, repertoire, rehearsal objectives and stage of preparation.

7. Scoring system

Provide an overall percentage and individual competency percentages.

Score	Classification
🟢 90–100%	Distinguished
🟡 80–89%	Proficient
🟠 70–79%	Developing
🔴 Below 70%	Priority for improvement
⚪ N/A	Insufficient evidence

Each assessment should include:

* Overall score
* Individual category scores
* Confidence level
* Assessment coverage
* Strengths
* Areas for improvement
* Three highest-priority recommendations
* Specific practice exercises
* Timestamped video evidence
* Comparison with previous assessments

Develop explicit behavioural scoring anchors for each competency.

Do not manufacture precision. Distinguish objectively measurable movement data from subjective musical interpretations.

Exclude unobservable criteria from the calculated score, disclose the adjusted weighting and avoid presenting incomplete assessments as comprehensive evaluations.

8. Computer vision and motion analysis

A central feature of Maestra will be the ability to analyze the conductor’s physical movements.

Investigate technologies including:

* Apple Vision
* Apple AVFoundation
* Core ML
* MediaPipe
* OpenCV
* Human pose estimation
* Hand landmark detection
* Object tracking
* Baton tip detection

The application should eventually identify and track:

* Head position
* Shoulders
* Elbows
* Wrists
* Hands
* Fingers where feasible
* Baton and baton tip
* Torso
* Hip alignment

Motion analysis metrics

* Beat locations
* Beat intervals
* Estimated conducting tempo
* Tempo consistency
* Gesture velocity
* Gesture acceleration
* Gesture amplitude
* Conducting plane
* Hand independence
* Hand mirroring frequency
* Movement smoothness
* Rebound characteristics
* Physical symmetry
* Excessive movement
* Gesture preparation
* Gesture completion

Account for camera perspective, occlusion, body proportions, intentional artistic variation and tracking uncertainty.

Video overlays

Provide optional visual overlays during playback.

Overlay	Colour
Dominant hand trajectory	Electric blue
Non-dominant hand trajectory	Purple
Baton trajectory	Champagne gold
Detected ictus points	Yellow
Postural alignment	Green
Potential concerns	Red

Include:

* Slow-motion playback
* Frame-by-frame navigation
* Adjustable motion trail duration
* Timeline markers
* Gesture tracing
* Side-by-side comparisons
* Before-and-after assessments
* Ability to isolate individual movement metrics

9. AI coaching and qualitative feedback

The AI should behave like an experienced, constructive graduate-level wind conducting professor.

Feedback should be:

* Specific
* Respectful
* Musically informed
* Evidence-based
* Actionable
* Encouraging
* Appropriate for an experienced music educator

Avoid generic compliments and unsupported criticism.

Every identified concern should ideally include:

1. What was observed.
2. When it occurred.
3. Why it may matter musically.
4. How it could affect the ensemble.
5. A suggested correction.
6. A practical exercise.

Example feedback

01:24 — Non-dominant hand independence — 72%

During the lyrical passage, your non-dominant hand begins mirroring the dominant hand’s beat pattern. This may reduce your ability to communicate phrase direction independently.

Suggested correction

Maintain a clear pulse with the dominant hand while allowing the non-dominant hand to communicate sustained airflow and phrase shape.

Practice exercise

Conduct a four-beat pattern while drawing a continuous eight-beat crescendo with the opposite hand. Repeat with a diminuendo and then reverse the musical direction.

Allow the conductor to tap the timestamp and immediately review the relevant recording segment.

Recognize that intentional mirroring, unconventional gestures, expressive timing and rubato may be musically appropriate.

10. Camera setup and calibration

Develop an interactive camera positioning assistant.

Initial recommended setup:

* Landscape orientation.
* Stable tripod.
* Approximately 3–5 metres from the conductor.
* Camera positioned from an ensemble member’s perspective.
* Approximately chest height.
* Entire conducting range visible.
* Both hands and baton tip visible.
* Head, shoulders, torso and hips visible.
* Music stand positioned to minimize obstruction.
* Adequate lighting.
* Contrasting background and clothing.
* Preferably 1080p at 60 fps.
* Clear audio capture.

Eventually implement automatic pre-recording checks.

* Face detected
* Both hands detected
* Body framing acceptable
* Baton visible
* Lighting acceptable
* Camera stable
* Audio available
* Conducting range unobstructed

Include a calibration exercise where the conductor conducts several measures using her complete gesture range.

11. Assessment modes

Develop the following modes progressively.

Free Conducting

General conducting technique without requiring a score.

Score-Based Assessment

Compare gestures, timing and interpretation with an uploaded score.

Support MusicXML initially, with PDF score recognition investigated later.

Metronome Challenge

Assess pulse consistency, accuracy, subdivision and tempo maintenance against a reference click.

Expressive Conducting

Focus on lyrical gestures, phrasing, dynamics, articulation and musical character.

Live Rehearsal

Evaluate rehearsal strategies, verbal instruction, pacing and ensemble response.

Mock Graduate Examination

Provide a structured assessment based on a researched graduate-level conducting rubric.

Practice Lab

Provide targeted exercises for individual competencies.

12. Application screens

Design the following primary screens.

Home

* Welcome, [name]
* Start new assessment
* Recent assessment
* Current practice focus
* Progress summary
* Recommended exercise

Record

* Assessment type
* Ensemble selection
* Repertoire information
* Camera setup
* Live calibration
* Record video
* Import video

Analysis

* Overall score
* Colour-coded competency breakdown
* Interactive video player
* Motion overlays
* Timestamped feedback
* Strengths and weaknesses
* Recommended actions

Practice

* Personalized exercise library
* Daily practice plan
* Metronome
* Gesture exercises
* Completion history

Progress

* Historical assessments
* Trend graphs
* Individual competency development
* Repertoire history
* Before-and-after comparisons
* Weekly and monthly summaries

Settings

* Conductor profile
* Dominant hand
* Baton preferences
* Assessment preferences
* Privacy controls
* Recording quality
* Data management
* Export controls

13. Privacy and security

The conductor works with high school students, so privacy is particularly important.

Design the application with:

* Local processing wherever practical.
* Local storage by default.
* Explicit consent before uploading recordings.
* Clear disclosure of external AI processing.
* Student privacy protections.
* Configurable recording retention.
* Easy deletion of recordings and assessments.
* Secure API credential management.
* No automatic sharing of recordings.
* No use of recordings for model training without explicit authorization.
* Options to exclude, crop or blur students where appropriate.

Investigate applicable school board policies and privacy legislation before deploying live classroom analysis.

14. Technical architecture

Our preferred end product is a native iPhone application.

Evaluate the following technology stack:

Component	Preferred technology
Interface	SwiftUI
Camera	AVFoundation
Video playback	AVKit
Body tracking	Apple Vision
Hand tracking	Apple Vision or MediaPipe
Machine learning	Core ML
Audio analysis	AVAudioEngine / Accelerate
Local persistence	SwiftData
Charts	Swift Charts
AI coaching	Multimodal AI API
Score analysis	MusicXML
Report generation	PDFKit

Consider Python-based computer vision prototypes where useful for validating algorithms before integrating them into the iPhone application.

Keep the AI integration modular so that we can evaluate OpenAI, Anthropic and other appropriate providers without rewriting the entire application.

Recommend an architecture based on practical feasibility, performance, privacy, development complexity and operating costs.

Explain any recommended departures from the proposed technology stack.


16. Development roadmap

V1.0 — Foundation

* Application design
* Navigation
* Camera setup guide
* Recording and importing
* Manual assessment
* Basic scoring
* Practice library

V1.1 — Motion tracking

* Body pose detection
* Hand tracking
* Gesture trajectories
* Video overlays
* Slow-motion review

V1.2 — Conducting metrics

* Beat detection
* Tempo estimation
* Ictus consistency
* Hand independence
* Movement efficiency
* Conducting pattern analysis

V1.3 — AI conducting coach

* Multimodal video analysis
* Timestamped critique
* Personalized recommendations
* Confidence ratings
* Adaptive exercises

V1.4 — Rehearsal analysis

* Audio processing
* Speech transcription
* Playing versus talking analysis
* Rehearsal pacing
* Instructional feedback

V1.5 — Score integration

* MusicXML importing
* Score-following research
* Dynamics and articulation comparisons
* Repertoire-specific critique

V2.0 — Professional development platform

* Persistent historical assessments
* Advanced progress tracking
* PDF reports
* Faculty review
* Assessment comparisons
* Personalized development plans

17. How I want you to work with me

Act as my:

* Senior iOS software engineer
* Product designer
* Computer vision engineer
* AI integration specialist
* Music education research assistant
* Technical project manager

Work iteratively with me.

I am the product owner. Explain technical decisions in accessible language and handle the implementation yourself wherever possible.

Follow these principles:

* Build working functionality in manageable increments.
* Avoid trying to build the entire application in one iteration.
* Test each major feature.
* Maintain a clean and modular codebase.
* Use version control.
* Maintain a development changelog.
* Document important architectural decisions.
* Identify technical limitations honestly.
* Clearly label simulated data.
* Never present fabricated AI analysis as genuine analysis.
* Recommend improvements proactively.
* Consider commercial scalability without unnecessarily complicating the personal-use version.
* Avoid introducing recurring expenses without discussing them with me.

Maintain the following project documentation as we progress:

* README.md
* PROJECT_BRIEF.md
* ROADMAP.md
* CHANGELOG.md
* ARCHITECTURE.md
* ASSESSMENT_RUBRIC.md
* NEXT_STEPS.md
* AGENTS.md
* CLAUDE.md

Keep the documentation current so I can switch between ChatGPT, Codex and Claude Code without losing important project context.

18. Your first assignment

Begin by:

1. Inspecting any existing project files I provide.
2. Assessing my laptop’s available development environment.
3. Reviewing the existing application and identifying technical limitations.
4. Recommending an appropriate architecture.
5. Establishing the project documentation and version control.
6. Getting the existing application running locally where possible.
7. Identifying the most practical path to testing it on the conductor’s iPhone.
8. Developing a plan for our first genuine computer vision feature.

Prioritize a working prototype capable of tracking both hands and displaying their movement trajectories over an imported conducting video.

This will become the foundation of Maestra’s automated conducting analysis.

Let’s build Maestra.
