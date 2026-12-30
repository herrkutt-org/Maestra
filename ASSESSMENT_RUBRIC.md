# Assessment rubrics

> **Status: conducting technique, version 2. Version 1 was built into the app in 0.6 as a self-assessment.** The categories and weights are
> the product owner's. The score descriptions are Maestra's own wording, informed by the sources below. No source has reviewed
> or endorsed them, and the app says so. They still need review by the conductor and ideally a conducting teacher.
> The rehearsal rubric is still an unresearched draft.

The descriptions, sources and exercises live in `Sources/MaestraRubric`, so the app and this project cannot drift apart.

## Conducting technique

"Evidence" is an engineering estimate of what the app could use, not an academic judgement.

| Category | Weight | Likely evidence |
|---|---|---|
| Beat clarity and ictus | 12% | Measurable from motion |
| Tempo and rhythmic precision | 12% | Measurable from motion and audio |
| Non-dominant hand independence | 10% | Partly measurable; mirroring can be intentional |
| Expressive and lyrical gestures | 10% | Interpretive |
| Dynamics and articulation | 8% | Interpretive; gesture size is measurable |
| Preparatory gestures and breathing | 8% | Partly measurable |
| Cueing and releases | 8% | Needs score or audio context |
| Posture and physical alignment | 6% | Partly measurable, depends on camera angle |
| Economy of motion | 6% | Measurable, but its meaning is interpretive |
| Eye contact and engagement | 5% | Weak evidence at 3–5 m |
| Musical interpretation and phrasing | 10% | Interpretive |
| Facial expression and communication | 5% | Weak evidence at 3–5 m |
| **Total** | **100%** | |

The planned music and conducting comparison (`docs/MUSIC_COMPARISON.md`) could later support "Tempo and rhythmic precision",
but it stays an observation and feeds no score until it has been tested on real recordings.

## Rehearsal technique

| Category | Weight |
|---|---|
| Identification of musical problems | 15% |
| Effectiveness of corrective strategies | 15% |
| Clarity of verbal instructions | 10% |
| Rehearsal pacing | 10% |
| Playing versus talking time | 10% |
| Listening and diagnostic accuracy | 10% |
| Positive reinforcement and rapport | 10% |
| Musical demonstration | 5% |
| Efficiency of transitions | 5% |
| Evidence of ensemble improvement | 10% |
| **Total** | **100%** |

## Score bands

90–100 Distinguished · 80–89 Proficient · 70–79 Developing · below 70 Priority for improvement · Can't tell

The conductor picks a level, not a percentage. Each level counts as one figure when averaging: 95, 85, 75 or 60. The first three
are the middle of their band; 60 is a convention, because "below 70" has no natural middle.

## Scoring rules

- Leave out anything that could not be observed, rescale the remaining weights, and show the adjusted weights and coverage.
- Show no overall figure when less than 60% of the weighting was scored. The 60% is a judgement, not a published standard.
- Label every score as measured, interpreted or self-assessed. Today every score is self-assessed.
- Show measurements beside a category as information only. They never set or change a score.
- "Work on next" ranks categories by distance from the top level multiplied by weight.
- Increase `Rubric.version` when a description or weight changes, so old and new assessments are not compared blindly.

## What the research supports (30 December 2026)

| Category | Support |
|---|---|
| Beat clarity, cueing | Scored in a master's form and in undergraduate rubrics; covered by conducting texts |
| Hand independence, expression, phrasing | Scored in a master's form (as a coordinated left hand, expression, interpretation) and one undergraduate rubric. Independence is a graduate course goal |
| Eye contact | Scored in a master's form together with face and cueing, and in one undergraduate rubric |
| Dynamics and articulation, preparation, releases | Scored in both undergraduate rubrics; size, style, attacks and releases are graduate course goals. No graduate form read scores the breath alone |
| Tempo | Scored in one undergraduate rubric; speed and rubato are graduate course goals |
| Posture | Conducting texts, which disagree on details such as arm height. Indiana asks for it to be visible in graduate audition videos |
| Facial expression | Scored in a master's form, but only together with eye contact and cueing. The levels are Maestra's own |
| Economy of motion | A few conducting texts and Heidel's handout only. The levels are Maestra's own |

One of the rubrics (Oral Roberts) describes its top three levels as meeting the standard in 90%, 80% and 70% of the piece for
most criteria, which happens to match the bands in the brief.

### Sources read

1. Pacific Lutheran University. *Junior BME Assessment Jury Rubric: Instrumental Conducting* (revised spring 2021).
   Undergraduate. Its left-hand levels run from only mirroring to independence.
2. Oral Roberts University. *Conducting MUS 333, Music Department Rubric 2.6*. Undergraduate.
3. Hanna-Weir, S. (2013). *Developing a Personal Pedagogy of Conducting*. DMA dissertation, University of Maryland. Compares
   conducting texts and the course materials of 22 teachers, mostly choral and mostly undergraduate.
4. Morrison, Price, Smedley and Meals (2014). *Frontiers in Psychology*, 5, 806. doi:10.3389/fpsyg.2014.00806
5. Kumar and Morrison (2016). *Frontiers in Psychology*, 7, 1049. doi:10.3389/fpsyg.2016.01049
6. Fuchs, C. (January 2015). Left Hand Independence. *The Instrumentalist*.
7. Whitwell, J. L. (2006). *Conducting and Teaching: We Must Excel at Both*. Midwest Clinic handout.
8. Fleming, K., and Rudy, H. *Incorporating Artistry in Beginning Conducting Courses*. University of Illinois handout.

Added in version 2. The product owner supplied an AI-written research summary; each item below was then checked against the
original document:

9. Washington State University. *Master of Arts Degree Conducting Assessment* (2022). **Graduate.** Seven items, each scored 1
   to 6, with no weights shown.
10. ABRSM. *Music Directing Diplomas Qualification Specification* (from 2024), FRSM. **Equivalent in level to a master's.** Marks
    overall direction, not separate techniques.
11. University of Florida. *MUG 6105/7106 Graduate Conducting* syllabus (2023). **Graduate**, choral and orchestral. Course goals.
12. Indiana University. *Wind Conducting* audition requirements (2027-28). **Graduate.** What must be visible, not how it is scored.
13. Heidel, R. M. (2021). *Conducting/Rehearsal Self-Evaluation Form*. For band directors; level not stated.

The summary also describes works by Green, Rudolf, Reynolds, Corporon, Haithcock, Seaman, Seddon and Silvey, among others.
Those were **not** checked, so nothing in the app cites them. Haithcock's article and Silvey's 2013 study could not be opened.

Links are in `Sources/MaestraRubric/Rubric.swift`.

### Limits of this research

- **The descriptions are informed by graduate sources but are not a graduate standard.** One master's form was found, and it
  gives a general 1 to 6 scale without describing each level per category. No source supports these twelve weights.
- Green, Rudolf, Labuta, Hunsberger and Ernst, Phillips and others were read **through Hanna-Weir's dissertation**, not directly.
- No usable material by Reynolds or Corporon was found beyond passing mentions.
- Searches found no grading criteria from Eastman, Michigan, Northwestern, Indiana, North Texas, British Columbia or Toronto.
  Hanna-Weir reproduces one general grading scale from Michigan and quotes course goals from Toronto and North Texas.

## Still to do

- Review the descriptions with the conductor, and ideally a conducting teacher.
- Ask wind conducting programs or the conductor's own teachers for a recital or jury form that describes each level.
- Consider the main gap at graduate level: did the ensemble respond as intended? Both the master's form and the FRSM look for
  it. It needs the sound of the players, so it belongs with the live ensemble stage.
- Read Green, Rudolf and Hunsberger and Ernst directly.
- Research the rehearsal rubric before building rehearsal analysis.
