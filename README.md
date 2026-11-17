# Cronbook

A native macOS (SwiftUI) app for managing scheduled jobs. Jobs run through **launchd** (user agents in
`~/Library/LaunchAgents/com.cronbook.*.plist`), so they keep running when the app is closed.

- Create, edit, pause and delete jobs
- Bash or Python, written inline or pointing at a file on disk
- Repeat every N seconds/minutes/hours/days, or at a set time on chosen weekdays
- Health dashboard: status, recent run strip, success rate, last/next run, live log
- Run Now, per-job env vars and working directory
- Import existing launchd agents (e.g. a hand-written `StartInterval` plist)

## Build

    ./build.sh            # builds build/Cronbook.app
    ./build.sh install    # also copies it to /Applications

Requires Xcode command line tools / Swift 5.9+, macOS 14+.

## Where things live

| What | Path |
| --- | --- |
| Job definitions | `~/Library/Application Support/Cronbook/jobs/` |
| Generated scripts & runners | `~/Library/Application Support/Cronbook/scripts/` |
| Run history (JSONL) | `~/Library/Application Support/Cronbook/history/` |
| Logs | `~/Library/Logs/Cronbook/` |

Each run goes through a small generated wrapper that appends output to the log and records start/end/exit code.
Laptop asleep at the scheduled time? launchd runs the job on wake; interval jobs are flagged **Late** if they miss two intervals.
