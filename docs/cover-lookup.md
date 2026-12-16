# Album artwork

Sylphia reads artwork for the selected song and the visible song rows. A local worker checks embedded chart art, companion images and audio tags before it looks in the permanent cover cache. To supply your own cover, put a matching JPG, PNG or WebP beside the audio or chart. A companion can share the same filename stem or use a name such as **cover.jpg**. Embedded chart artwork takes priority.

With **Settings → General → Online access** on, missing artwork can be looked up through [MusicBrainz recording search](https://musicbrainz.org/doc/MusicBrainz_API/Search) and the [Cover Art Archive](https://musicbrainz.org/doc/Cover_Art_Archive/API). No account or API key is required. The search uses the artist and track title from the song label. A song without an artist needs a close duration match, checked locally. Sylphia does not upload audio, profiles, chart files or their paths. It requests front covers by release or release-group ID. HTTPS image redirects are limited to the archive hosts.

The Windows client writes successful downloads under **%APPDATA%\Sylphia\covers**. Cached artwork stays available offline across restarts without an expiry date. Each filename is a hash of the song identity. Images belong to their respective rights holders. A track with no matching release, unavailable artwork, or a connection error keeps the fallback image. Turning off online access stops further web lookups and leaves existing files intact.

## Distribution

An independent worker spaces [MusicBrainz requests](https://musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting) more than a second apart. For distribution, set the Nim string define **SylphiaCoverContact** to a public maintainer URL or email address to include in the application's User-Agent. No player contact information is used.
