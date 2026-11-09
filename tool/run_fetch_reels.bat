@echo off
REM Switches the console codepage to UTF-8 so Kannada query text in the
REM log below is readable instead of showing as mojibake.
chcp 65001 > nul
REM Runs fetch_youtube_reels.js on a schedule. Logs to fetch_log.txt so
REM you can check results, since a scheduled run has no visible console.
REM No --query is passed, so the script uses its own default query plan
REM (8 Kannada-relevance queries + 2 general ones, an 80/20 split), with
REM a --kn-ratio cap enforcing that split on what actually gets written.
REM To change volume, edit --max below. To change the query plan itself,
REM edit DEFAULT_QUERY_GROUPS in fetch_youtube_reels.js (avoids passing
REM non-ASCII text as a batch-file argument, which is unreliable).
REM To change the schedule, open Task Scheduler, find the
REM KisanDesk Fetch Reels task, and edit its Triggers.

cd /d "%~dp0"

set /p YOUTUBE_KEY=<.youtube_key

echo ==================================================== >> fetch_log.txt
echo Run started: %date% %time% >> fetch_log.txt

node fetch_youtube_reels.js --key=serviceAccountKey.json --youtube-key=%YOUTUBE_KEY% --max=50 >> fetch_log.txt 2>&1

echo Run finished: %date% %time% >> fetch_log.txt
echo. >> fetch_log.txt
