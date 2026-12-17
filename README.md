# Hannah Dong · Digital Health Portfolio

[Open the portfolio](https://huanjiao.github.io/digital-health/) · [SQL examples](https://github.com/huanjiao/hannah-dong-digital-health/tree/main/SQL)

I study how people understand AI predictions about their health. My [featured study](https://huanjiao.github.io/digital-health/bmi.html) compares survey-based predictions with measured BMI in the 2017–2018 National Health and Nutrition Examination Survey.

The portfolio includes eight research and coursework projects in Python, R, Tableau, SQL and dashboard design. Each project page links to its figures, code or report. The two SQLite examples use fictional or synthetic data.

## Computer Science & Engineering for Digital Health

### Capstone Project PawVita

[Open the interactive visualizer](https://huanjiao.github.io/digital-health/pawvita.html) · [Engineering notes](PawVita.md) · [JavaScript source](pawvita.html) · [Automated tests](PawVita.test.cjs)

Try changing a 15-minute outdoor walk to an indoor setting. Follow the execution trace to see which constraints remove candidates and how the remaining options are scored. The demo uses a deterministic rule engine, a linear-time selection algorithm and replayable states. It illustrates human-centered interaction design, not a clinically validated recommendation system.

Run `node --test PawVita.test.cjs` with Node.js 18+ to check the embedded engine, including all 189 supported combinations. Alternatively, use **Run tests** inside the demo.

## Run locally

Serve this folder with a static web server such as `python3 -m http.server 8000`, then open `http://localhost:8000/`. The site uses relative links and requires no build step.
