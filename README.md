<p align="center">
  <img src="docs/icon.png" width="112" alt="Cronbook icon">
</p>

<h1 align="center">Cronbook</h1>

<p align="center">
  <strong>Your scheduled scripts, out in the open.</strong><br>
  <em>A macOS app for writing, scheduling and checking the scripts that run on their own.</em>
</p>

“Did the backup run last night?” “When did that sync last work?”

Scheduled scripts on a Mac usually live in hand-written plists and run out of sight. Cronbook keeps
them in one window: write a Bash or Python script, pick when it runs, and see straight away which jobs
are healthy, which are failing and which have gone quiet.

## Every job at a glance

<p align="center"><img src="docs/screenshots/cronbook-overview.jpg" width="800" alt="The Cronbook overview: six jobs as cards, each with a status badge, schedule, a strip of recent runs in green and red, and when it last and next runs"></p>

Each card shows the job's last 20 runs as a strip of green and red, when it last ran and when it runs
next. Counts across the top show how many jobs are healthy, failing, late or paused.

## What happened, and why

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/cronbook-failing.jpg" alt="A failing Python job with its success rate, recent runs and a log showing the error"></td>
    <td width="50%"><img src="docs/screenshots/cronbook-healthy.jpg" alt="A healthy Bash backup job with its schedule, last run, next run and log"></td>
  </tr>
  <tr>
    <td align="center">A failing job shows its exit code, success rate and the error in its log.</td>
    <td align="center">A healthy job shows its last run, next run and how long it took.</td>
  </tr>
</table>

## Write it, then schedule it

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/cronbook-edit-bash.jpg" alt="Editing a Bash job that repeats every 5 minutes"></td>
    <td width="50%"><img src="docs/screenshots/cronbook-edit-python.jpg" alt="Editing a Python job that runs at 08:30 on weekdays"></td>
  </tr>
  <tr>
    <td align="center">Repeat every few minutes, hours or days.</td>
    <td align="center">Or run at a set time on the days you choose.</td>
  </tr>
</table>

## Simple, reliable, yours

- **Keeps running when Cronbook is closed.** Jobs are scheduled with launchd, the Mac's own scheduler,
  so the app only needs to be open when you want to look.
- **Bash or Python.** Write the script in the app, or point at a file you already have.
- **Run Now, Pause, Edit.** Try a job straight away, or stop it without deleting it.
- **Live log.** Output from every run is collected in one log, which updates while you watch.
- **Spots missed runs.** A repeating job that misses two runs in a row is marked *Late*.
- **Working directory and environment variables** can be set per job.
- **Import what you already have.** Existing scheduled launch agents in `~/Library/LaunchAgents`
  can be turned into Cronbook jobs. The original plist goes to the Trash.

## Install

Cronbook is built from source. You'll need macOS 14 or later and the Xcode command line tools
(`xcode-select --install`).

```sh
git clone https://github.com/KatieLG/cronbook.git
cd cronbook
./build.sh install
```

This builds the app and copies it to `/Applications/Cronbook.app`. Open it from Launchpad or Spotlight.
Run `./build.sh` on its own to build `build/Cronbook.app` without installing.

<sub>
Jobs are saved in <code>~/Library/Application Support/Cronbook/</code> (definitions, scripts and run history)
and each has a launch agent at <code>~/Library/LaunchAgents/com.cronbook.*.plist</code>.
Logs are in <code>~/Library/Logs/Cronbook/</code>.
If the Mac is asleep when a timed job is due, launchd runs it on wake.
To change the app icon, edit <code>Resources/AppIcon.swift</code> and run <code>./make-icon.sh</code>.
</sub>
