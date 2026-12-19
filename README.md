# CV Tailor (local)

A private app on your Mac. Give it a job post (screenshot, link or pasted text) and it scores your fit,
tailors your master CV to the job, and drafts the email, cover note, LinkedIn note and form answers.
You review everything. Nothing is sent until you send it yourself.

## Start on your Mac (one time)

1. Unzip this folder somewhere, for example `~/Apps/cv-tailor-local`.
2. In Terminal:
   ```
   cd ~/Apps/cv-tailor-local
   ./setup.sh
   ```
3. Make sure Claude Code is installed and signed in: run `claude` once in Terminal and sign in with your Claude account.
   That is what lets the app write with your Claude subscription, with no API key.

## Every time

```
cd ~/Apps/cv-tailor-local
./run.sh
```
Your browser opens http://127.0.0.1:8765. Press Ctrl+C in Terminal to stop.

First time in the app: fill in **Profile**, then import your **Master CV** (Word, PDF or text) and check the imported text.

## How a job goes

1. **New job:** drop a screenshot (or press ⌘V), paste a link, or paste the text. You get a fit score straight away.
2. **Tailor CV and drafts:** about a minute with Claude Code.
3. **Review:** the CV tab shows what changed from your master CV. "Check before sending" lists anything in the
   tailored CV that your master CV doesn't show (a skill, certification or number). Remove it, or add it to your
   master CV with "I have this" if it's true.
4. **Word file / PDF:** saved to `Documents/CVTailor`.
5. **Open email draft:** opens your Mail app with the subject and body filled in. Attach the CV, check it, press Send there.
6. **I applied:** the job moves to applied with a follow-up date 5 working days later, shown on the Jobs list.

## Privacy

- Your profile, master CV and jobs live in one encrypted file (`~/Library/Application Support/CVTailor/vault.enc`).
  The key is in your macOS Keychain under "cv-tailor-local".
- Aadhaar and PAN: only the last 4 characters can be kept, by design.
- When the app asks Claude to write, it sends the job post and your CV with phone, email, ID numbers, birth date and
  your private profile fields removed. Claude Code runs with no tools, no extra servers, and no session saved on disk.
  The app adds your contact line and signature back itself on your Mac.
- The app only answers on 127.0.0.1, and only to its own page.
- Exported CVs in `Documents/CVTailor` are normal files, so treat them like any CV.

## Settings

- **AI engine:** Claude Code (default), a local model through Ollama (fully offline; install Ollama and pull a model,
  for example `ollama pull llama3.1:8b`), or Off (fit score only).

## Tests

```
./.venv/bin/python -m pytest -q
```

## Coming next

- Phase 2: Gmail connected by Google sign-in, Send button with the CV attached, reading replies, tracker reminders.
- Phase 3: Chrome extension that prefills career-site forms for you to finish, iPhone Share-menu Shortcut, packaged Mac app.

Fit scoring and the "only true facts" rule come from Community Copilot's Jobs Radar.
