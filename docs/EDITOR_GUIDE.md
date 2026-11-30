# Editor guide

How to put content on Rooterium. Everything happens in the admin:
**https://rooterium.pocketapp.ch/admin/** (log in with your own account).

The menu on the left has: **Pages**, **Images**, **Documents**,
**Map & directory** (Places, Events, Projects), **Newsletter**, **Reports**
and **Help**.

Three things apply to everything below:

- **Save draft** keeps your work private. **Publish** puts it on the site.
  **Preview** shows it before you publish.
- **Facts only from sources** you list in the article. Armenian script only
  from a verified source, never typed from memory or made by AI.
- **Images, audio and video only with clear rights.** AI images are for
  atmosphere (halls, covers), never to show what a real object, symbol or
  place looks like. Articles use real, credited photos.

---

## 1. Images

**Images → Add an image** (drag files into the box, or "Choose from your
computer"). JPG, PNG, WebP or AVIF, at most **10 MB** each. Send larger files
to the maintainer.

After uploading, open the image (**Images** → click it) and fill in:

| Field | What to write |
|---|---|
| Title | A short name for you, e.g. "Geghard from the valley" |
| Alt text * | What the picture shows, for people who cannot see it: "Geghard Monastery among trees at the foot of rocky slopes". Not "image of…" |
| Credit * | Shown under the image: "Photo: Name / Wikimedia Commons" or "Photo: Name" |
| Licence * | e.g. "CC BY-SA 4.0", "With permission", "Public domain" |
| Source URL | Where the image comes from (the Commons page, the photographer's site) |
| Collection | Leave "Root". "Temple" holds the temple images and videos |

**Focal point.** On the same page, under **Image focal point**, drag a box
around the most important part (a face, the cross-stone, the doorway). The
site crops images for phones and cards around this box. Set it for every
hall image and cover. Check the result on your phone.

## 2. Add an article

Articles are called **Story** in the admin.

1. **Pages** → click the section (e.g. *Symbols*) → if the article belongs
   in a category, click the category (e.g. *Cross and khachkar*).
2. Click **+** (Add child page) next to the title → **Story**.
3. Fill in the **Content** tab:

| Field | What to write |
|---|---|
| Title * | The headline |
| Date * | Shown on the article; newest articles come first |
| Teaser * | One or two sentences (max. 300 characters) for cards and share previews |
| Hero image * | The big photo at the top: a real, credited photo |
| Body * | The text, built from blocks (see below) |
| Sources | One line per source: title, link, note (author, page, year) |
| Related places | Tick the places on the map that the article is about (see 4) |

**Blocks in the body.** Click **+** between blocks to add one:

- **Paragraph**: text with bold, italic, links and lists.
- **Heading**: *Heading* for a new part, *Subheading* below it.
- **Quote**: a short quote with who said or wrote it.
- **Image**: an image from Images, with an optional caption. The credit
  comes from the image.
- **YouTube video**: the link and a title. It only loads from YouTube after
  the reader clicks.
- **Audio**: see 5.
- **Book excerpt**: two or three sentences from a book, never whole pages.

4. **Promote** tab (optional): **Title tag** and **Meta description** change
   what search engines and share previews show (see 6). Leave **Slug** (the
   web address) as it is unless the title changed a lot.
5. **Preview**, then **Publish**.

## 3. Add a category with a cover

1. **Pages** → click the section → **+** (Add child page) → **Category page**.
2. **Title**, **Introduction** (one sentence: what the category covers) and
   **Cover image** (optional; landscape, set its focal point). Without a
   cover the card shows the title on a dark card.
3. **Publish**.

**Order of the categories:** in the section's page list, click **Sort**
(top left of the list), then drag the rows. The site shows them in this
order.

## 4. A place on the map, linked to an article

1. **Map & directory → Places → Add place**.
2. Fill in **Name**, **Section**, **Latitude** and **Longitude** (decimal
   numbers, e.g. 40.140425 and 44.818511; copy them from the place's
   Wikipedia page, "Coordinates", or from OpenStreetMap), and a **Short
   description** (one or two sentences, shown on the map card). Tick **To
   be checked** while you are not sure; untick it when you have verified it.
3. **Publish**.
4. Open the article (**Pages** → … → the story), tick the place under
   **Related places**, and **Publish** the article.

The article then shows the place with **Show on the map**, and the place's
card on the map links to the newest article about it.

## 5. Hall images, videos and audio

### Hall images, portal and chapel (temple images)

Send the **originals** to the maintainer: **PNG** (or high-quality JPG),
**16:9**, at least **1920 px wide** (the 2048 × 1152 images from Higgsfield
are right), no text in the image. The maintainer's script makes the web
versions (smaller WebP files) and loads them into the admin. You do not
need to resize anything.

You can also replace a hall image yourself: upload it under **Images**, set
its focal point, then **Pages** → the section → **Edit** → **Temple hall** →
**Hall image** → choose it → **Publish**. Each section page also has
**Root symbol**, **Motto** (one line over the hall image) and **Chapel cover
image** there.

### Videos (portal loop, entrance, descent into a section)

Send the **original MP4** to the maintainer: **16:9**, 720p or 1080p, **no
sound**, 5–6 seconds. A descent video starts on the chapel image and ends on
that section's hall image. The script turns it into a small web version
(H.264, 1280 × 720, under 3 MB) plus the still images that hold the first
and last frame. The maintainer then sets it as **Descent video** on the
section page.

### Audio (narrated stories, music)

Audio is uploaded by you, **without** the maintainer's script (there is no
conversion for audio):

1. **Documents → Add a document**: an **MP3** or **M4A** file.
   - Speech: MP3, mono, 64–96 kbit/s (about 0.5–0.7 MB per minute).
   - Music: MP3 128–192 kbit/s, or M4A (AAC).
   - Keep files under about **20 MB**. Send WAV or other formats to the
     maintainer for conversion.
2. In the article, add an **Audio** block: choose the file, then **Title**,
   **Caption** (optional: what is heard, where and when it was recorded),
   **Credit** (who speaks or plays, and the rights, e.g. "Narrated by …,
   with permission") and **Transcript** (the spoken words, or a description
   of the music: please add it for narrated stories).

The audio never starts by itself; readers press play.

## 6. Share previews

When someone shares a link (WhatsApp, Facebook, email…), the preview shows
a **title**, a **description** and an **image**:

| | Where it comes from |
|---|---|
| Title | The page's **Title tag** (Promote tab), otherwise its title |
| Description | The **Meta description** (Promote tab), otherwise the teaser (articles) or the introduction (sections, categories) |
| Image | Articles: their **hero image**. All other pages: the default image, the temple portal with "ROOTERIUM" |

Apps keep a preview for a while after the first share, so a change can take
days to show there. Until the site is announced it is hidden from search
engines.

---

Questions, or something the admin does not let you do: ask the maintainer.
Technical details are in `docs/data-model.md`; the design rules for images
are in `design/README.md`.
