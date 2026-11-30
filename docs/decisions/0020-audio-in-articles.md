# 0020: Self-hosted audio in articles

- Status: accepted
- Date: 2026-11-30

## Context

Articles will carry narrated stories and music (maintainer's request,
2026-11-30). The usual ways to embed audio (Spotify, SoundCloud, YouTube
audio) load third-party scripts and send the visitor's IP address
elsewhere, which ADR 0013 (privacy by default) rules out without a
two-click consent step. Videos are already Wagtail documents served
directly by Caddy (ADR 0019).

## Decision

1. An **audio block** in the article body (`stories.blocks.AudioBlock`):
   audio file (a Wagtail document), title, optional caption, credit
   (required, like the image credit) and an optional transcript.
2. **Formats: MP3 and M4A** (`WAGTAILDOCS_EXTENSIONS`); the block refuses
   other documents. Served directly from the media volume like the videos
   (range requests, Caddy's MIME types `audio/mpeg` and `audio/mp4`).
3. **The browser's own player** (`<audio controls>`): keyboard accessible
   by default, **never autoplay**, `preload="metadata"` (only the length
   loads before "play"). A download link is the fallback.
4. The **transcript** is plain text in a `<details>` element under the
   player, escaped (never rendered as HTML).
5. **No embeds** of Spotify, SoundCloud or similar for now; adding one
   needs its own ADR (two-click consent like YouTube, CSP entry).

## Consequences

- No third-party requests, CSP unchanged (`default-src 'self'` covers
  `media-src`).
- Audio files live in the media volume and its backups; the editor keeps
  them reasonably small (see `docs/EDITOR_GUIDE.md`).
- The player looks slightly different in each browser (native controls).
