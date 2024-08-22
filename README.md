# Libris: a free online library

A digital library app for **Android, iOS and the web**, built with Flutter.
It lets readers browse and read 70,000+ public-domain books from
[Project Gutenberg](https://www.gutenberg.org).

"Libris" is a working name and can be changed.

## Features

### Reader app (`/home`, `/explore`, `/library`, `/settings`)
- **Home**: greeting, a large "Continue reading" card, "New in the library" (librarian uploads), your uploads, trending books, rows for your favourite genres, and colourful theme and era tiles.
- **Explore**: instant search over 78,000+ books, plus browsing by **27 genres**, **19 themes** and **6 eras**. Each tile shows how many books it holds.
- **Browse pages** for any genre, theme or era, sortable by popularity, title, author, oldest or newest.
- **Book page**: genre-tinted header, facts (reads, language, era), genre, theme and era chips, a **Rights & source** card (licence, source, who added it), and **Report a problem**.
- **Reader** for text books, with page colours, fonts, size and spacing, chapters, bookmarks and find-in-book. A **PDF reader** opens uploads.
- **My Library**: Reading, Want to read, Finished, Favourites, Offline and My uploads shelves. **Upload PDF** adds private books.
- **Settings → Appearance**:
  - Mode: System, Light, Dark or Black.
  - 15 colour themes, each with a faded background pattern in its own colours
    (Ember: flames · Ocean: waves · Forest: ferns · Rose: petals · Midnight: stars ·
    Gold: sunburst · Teal: bubbles · Slate: mountains · Sakura: cherry blossoms ·
    Lavender: sprigs · Desert: dunes · Autumn: leaves · Frost: snowflakes ·
    Coffee: beans · Sky: clouds). Pattern strength: Off / Subtle / Visible.
  - 4 app fonts.
  - Text size, cover size, and "always use designed covers".
- **Settings → Make it yours**: your name for the greeting, favourite genres, and book language.

### Librarian portal (`/admin`)
A separate area with its own sign-in, look and navigation:
- **Dashboard**: counts, the latest open reports, and a reminder of the sharing rules.
- **Books**: upload, edit and delete shared PDFs. Each book has genres, themes, a **licence** and a **source**; both are required.
- **Reports**: what readers reported, filterable by open, resolved or all. Actions: mark resolved, **hide book**, delete.
- **Hidden**: books hidden from every reader, including catalogue books (for takedown requests). Show a book again from here.

- **Readers**: who has a library card, and password resets. Librarians never see what anyone reads.

### Library cards (`/card`)
Readers can use the app without signing in. With a library card (username and
password), their shelves, progress, bookmarks, reading days and preferences are
saved to the server and follow them to any device. The card shows their avatar,
name, card number and barcode, plus reading stats. If two devices change the same
book, the latest change wins. Personal PDF uploads, and progress in them, stay on
the device they were added on.

Accounts are stored in `server/data/accounts/`, with passwords hashed. **Back up
`server/data/`.** Use `https://` before putting the server on the internet:
over plain `http://`, passwords can be read in transit.

### Covers and branding
Catalogue books keep their original scanned cover where one exists. Otherwise
the app draws a cover in the genre's colours. The source's licence header,
footer and volunteer credit lines are removed from book texts, and the app
doesn't show the source's name. Some original scans carry volunteer credits,
so **Settings → Always use designed covers** replaces every catalogue cover.

## How it works

| Piece | Source |
|---|---|
| Catalogue, browse and search | Bundled `assets/catalog.json`: every public-domain text (~78,500), built from Project Gutenberg's official catalogue by `dart run tool/build_catalog.dart`. Genres, themes and eras come from each book's subject headings (rules in `lib/data/taxonomy_rules.dart`) |
| Summaries and subjects on book pages | [Gutendex](https://gutendex.com), optional (the page works without it) |
| Book text and covers | Project Gutenberg mirror `gutenberg.pglaf.org`, with `www.gutenberg.org` as fallback |
| Storage | Hive CE (files on mobile, IndexedDB on web) |
| State and routing | Riverpod 3, go_router |

Gutenberg's file servers don't send CORS headers, so **browsers can't
download books from them directly**. The web build therefore uses the small
Dart server in [`server/`](server/bin/server.dart). It:

- serves the built web app;
- proxies `GET /api/book/<id>` and `GET /api/cover/<id>`. Only numeric ids are accepted, so it isn't an open proxy.

Responses are cached in memory, up to 200 MB. Text responses are gzipped (the 7 MB catalogue downloads as about 2.6 MB). The mobile apps don't need the server.

### Why the catalogue is bundled

Gutendex (the free catalogue API) is often overloaded. Its topic and
deep-page queries were timing out after 100+ seconds when this was built.
The app therefore ships its own copy of the catalogue, which makes browse
and search instant, works offline, and doesn't depend on Gutendex. Re-run
`dart run tool/build_catalog.dart` now and then to pick up new books. The
script also tries Gutendex for popularity rankings and skips it if it's down.

## Uploading PDFs

### Your own PDFs (any reader)
My Library → **Upload PDF** → choose a PDF (up to 100 MB) → add a title,
author, description and category → **Upload**. The book is saved in the
browser's storage (web) or app storage (phone). "Clear" in Settings → Storage
never deletes your own uploads.

### Shared library PDFs (librarian)
1. Start the server with an admin password (pick your own):
   ```powershell
   cd server
   $env:ADMIN_PASSWORD = "choose-a-long-password"
   dart run bin/server.dart
   ```
   Without `ADMIN_PASSWORD`, the shared library is read-only.
2. Open the librarian portal at `/#/admin` (or Settings → Librarian portal)
   and sign in with that password.
3. **Books → Add book**: choose a PDF (up to 150 MB), optionally a cover
   image, fill in the details, genres, themes, **licence** and **source**, and
   confirm you have the right to share it.

Uploaded files are stored in `server/data/` (`books.json`, `files/`,
`covers/`, plus `reports.json` and `hidden.json`). Set `DATA_DIR` to keep them elsewhere, and back that folder up.
Admin sign-ins last 7 days, but they reset when the server restarts, so you
then sign in again. After 5 wrong passwords, sign-in is locked for 5 minutes.

**Phones and the shared library:** a phone can't reach `localhost`. Put your
PC's address in **Settings → Library server** (e.g. `http://192.168.1.20:8080`;
find it with `ipconfig`), or build with `--dart-define=SERVER_URL=...`. Plain
`http://` is allowed for testing; use `https://` for a real deployment.

**Copyright:** only share books that are public domain, your own work, or
that you have permission to distribute. The upload form asks the librarian to
confirm this.

## Running

**Easiest:** double-click `start-libris.bat`. It opens http://localhost:8091.
Keep using the same port: browsers keep each address's data separately.


```powershell
# Mobile (phone connected by USB, or an emulator)
flutter run

# Web: build the app, then serve it together with the proxy
flutter build web
cd server; dart run bin/server.dart          # http://localhost:8080

# Web during development (hot reload): keep the server above running, then
flutter run -d chrome --dart-define=SERVER_URL=http://localhost:8080/
```

Tests: `flutter test` (app) and `cd server; dart test` (upload API).
Analysis: `flutter analyze`.

## Deploying the web version

The web version needs one host that can run Dart, for example Google Cloud Run, Fly.io,
Render, or a VPS:

1. Run `flutter build web`.
2. Ship `build/web` and `server/` to the host.
3. Run `dart run bin/server.dart`. Set the `PORT` environment variable if the host requires it, and `WEB_ROOT` if `build/web` is in a different location.

You can also put the static `build/web` on any static host (GitHub Pages, Netlify and so on).
In that case, deploy the server separately and build with
`--dart-define=SERVER_URL=https://your-server/`.

## Notes and gotchas (this PC)

- **`google_fonts` is pinned to 8.x.** Version 9 uses the separate `material_ui` package, which doesn't work with Flutter's built-in Material.
- **`pdfrx` is pinned to 2.4.x.** 3.x compiles C code in a build hook, which breaks `flutter test` on this PC. The PDF reader creates its document reference once (`lib/ui/pdf_reader_page.dart`), because pdfrx 2.4 never loads a PDF if the viewer is rebuilt while its web engine starts up.
- **`hive_ce_flutter` is pinned to 2.5.x.** Version 2.6 compiles C code for Windows targets, which breaks `flutter test` here because there's no Visual Studio C++.
- **`android/gradle.properties` sets `kotlin.incremental=false`.** Kotlin's incremental caches fail when the project (D:) and the pub cache (C:) are on different drives.
- **The Android app id is `com.shazna.libris`, a placeholder.** Pick the final id before the first Play Store upload, because it can't be changed afterwards.
- **The release APK is currently signed with the debug key.** Set up a release keystore before publishing.

## Licensing

The books are public domain in the USA. Copyright laws differ in other
countries, and Project Gutenberg asks readers to check their local law. The
app removes Gutenberg's licence header and footer from the text, and it credits
Project Gutenberg as the source on each book page and in Settings. Please
consider [donating to Project Gutenberg](https://www.gutenberg.org/donate/) if
the app becomes popular.

## Ideas for next steps

- Optional accounts with cloud sync of library and progress (for example Firebase or Supabase).
- Page-turn (paginated) reading mode as an alternative to scrolling.
- EPUB support for books with images; reading statistics and goals; highlights and notes.
- Uploading your own EPUB or PDF books.
- A proper app icon and splash screen.
