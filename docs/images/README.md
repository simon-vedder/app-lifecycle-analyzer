# Images

`hero.png` (1600×640 base, rendered at 1.5×) sits at the top of the README and is the banner on the
tool page at simonvedder.com/tools/app-lifecycle-analyzer. It is rendered from `hero.source.html`
next to it, so a change is a text edit and a re-render, not a design tool session.

```bash
cd docs/images
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=1.5 --window-size=1600,640 --screenshot=hero.png "file://$PWD/hero.source.html"
```

`report.png` and `../screenshot.png` show `../sample-report.html`. `tools/New-SampleReport.ps1` builds
that page by running the script in `dist/` against a made-up tenant, so it shows what the download
produces and no real tenant was read. After a change to the report, from the repository root:

```bash
pwsh ./tools/New-SampleReport.ps1
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
"$CHROME" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=1.5 \
  --window-size=1600,1000 --screenshot=docs/images/report.png "file://$PWD/docs/sample-report.html"
"$CHROME" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=1.7 \
  --window-size=1600,1106 --screenshot=docs/screenshot.png "file://$PWD/docs/sample-report.html"
```

`hero.png` and `report.png` are copied into the tools site as `app-lifecycle-analyzer-hero.png` and
`app-lifecycle-analyzer-report.png`, the sample report as `public/samples/app-lifecycle-analyzer-report.html`;
keep them in step.
