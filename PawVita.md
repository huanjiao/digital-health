# Capstone Project PawVita
## Explainable Health Recommendation Visualizer
Hannah Dong · Computer Science & Engineering for Digital Health

Try 15 minutes, any setting, walking. The park walk wins with 40 points. Switch to indoors: the park walk is excluded, and the hallway walk wins with 35 points. Change the time to 2 minutes: the application returns no activity. These are fictional examples, not exercise prescriptions. No biometric data or stored profiles are used.

[Run the demo](https://huanjiao.github.io/digital-health/pawvita.html) · [Read the source](pawvita.html) · [View the test suite](PawVita.test.cjs)

## Engineering contract
- Paw.decide({minutes,place,preference}) accepts an integer from 0 through 20, a setting (any/in/out), and a preference (walk/stretch/none). Invalid inputs throw RangeError. Five immutable catalog records use stable ASCII IDs. The demo catalog is fixed.
- Every result has five frames (load, duration, setting, score, select), a winner or null, and a tie indicator. Each frame has rows, count, title, detail and pseudocode. New arrays keep previous states intact; rows are replaced, never mutated. A failed constraint is terminal. The interface reads this trace instead of recomputing a second recommendation.
- A minute is worth one point; matching a stated preference adds 25. This arbitrary policy prioritizes preference over duration; the score does not predict health benefit. The winner is selected with a linear scan and deterministic ID tie-break. The five snapshots take O(n) memory. A winner-only scan would need O(1) extra space.
- Paw.transition(state,event,target) handles play, pause, seek, tick. The UI owns one timer, cancels it on input, and pauses when hidden. Use buttons to walk the trace or select a stage. Open a candidate to see its evidence. Changes replace the trace and show the new outcome immediately.
- The page is self-contained. The portfolio homepage links to pawvita.html. The engine and tests are available in the demo. From the repository root run `node --test PawVita.test.cjs` (Node 18+), or open [Source & tests](https://huanjiao.github.io/digital-health/pawvita.html#source) in the demo. No account, network, telemetry or API key is needed to run it.

## Limits and next steps
A 3-minute seated stretch is an example option, not an assumption about ability. The system does not know pain, disability, contraindications or individual circumstances. It does not learn from users. Before deploying any coaching tool, involve prospective users and qualified professionals in reviewing the rules and wording. An HCI study could test whether users can predict which input would change a suggestion, identify incorrect assumptions, or choose to skip it.
