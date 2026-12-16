# Discover songs

Open **Library → Songs → … → Discover songs**. Search by song name, map ID, mapper or difficulty. Multiple words narrow the results together. Page through six results at a time. **Open** selects an installed map in the library. **Install** downloads a playable map when online access is enabled. A map flagged as broken remains searchable and is marked unavailable.

## Offline browsing

Opening Discover reads local metadata only. It tries the first usable catalogue in this order.

1. Sylphia's saved catalogue at `%APPDATA%\Sylphia\catalog_cache.json`.
2. A local `.mapdb_cache.json` or `data\online\catalog_cache.json` in the Sylphia folder.
3. Rhythia 2, SS+, and Rhythia installation caches in the same roaming application data tree, including Godot and Redot's app_userdata directories.
4. The MapDB snapshot embedded in the Nim library at compile time.

The snapshot in [src/catalog_mapdb.json](../src/catalog_mapdb.json) was prepared from the legacy client's local cache of the [public Rhythia MapDB feed](https://cdn.rhythia.net/index.json). It contains 2,182 map records, including 277 flagged as broken. The snapshot keeps map IDs, titles, credited mappers, versions, difficulty numbers and names, note counts, broken flags and canonical public map links. It contains no music, profile files, scores, local paths or replays. Review the catalogue's redistribution terms before publishing a release.

The reader accepts raw legacy dictionaries and the Redot edition's online_catalog envelope. A wrapped payload must match its recorded byte size and SHA-256 digest. An invalid cache falls through to the next source. The program leaves the other games' folders unchanged.

## Network access

**Refresh online** requests the original project's HTTPS endpoint, `https://cdn.rhythia.net/index.json`, on demand. A valid response replaces only Sylphia's local catalogue cache. Failed refreshes fall back to local metadata. Online availability of the legacy service and individual maps may change. The map list and installed songs remain accessible offline.

An optional `catalog_url.txt` in the Sylphia user directory overrides the endpoint with a single direct HTTPS URL. The file is unnecessary for default browsing, refresh or canonical MapDB downloads. Other download hosts require a configured custom catalogue. Use trusted providers. Windows handles TLS and certificate verification through WinHTTP. URLs must use HTTPS on the default port and a DNS name. Use plain ASCII or punycode for hostnames and percent-encode spaces. Redirects, cookies, automatic authentication, alternate ports, numeric IP addresses, fragments and embedded credentials are disabled.

## Service format

The reader accepts an array, a dictionary keyed by map ID, or either of these inside a `maps` property. A minimal example is shown below. The domain in the example is for documentation only.

```json
{
  "maps": {
    "ripple": {
      "name": "Ripple",
      "author": ["Mapper"],
      "version": 1,
      "difficulty": 4,
      "difficulty_name": "Expert",
      "note_count": 851,
      "download": "https://maps.example.org/ripple.sspm"
    }
  }
}
```

Array entries require an explicit `id`. IDs contain 1–128 lowercase letters, digits, hyphens or underscores and cannot begin with an underscore. The first valid entry for each ID wins. Version is an integer from 0 to 1,000,000 and difficulty from −1 to 10. An optional `broken` boolean blocks installation. An optional `sha256` string must contain the 64 hexadecimal digits of the complete SSPM download. A checksum supplied by a catalogue detects accidental mismatches but cannot establish trust in that catalogue.

## Installation and limits

A single background worker handles catalogue and install requests. It accepts a direct HTTP 200 response, reads bounded chunks and checks cancellation between operations. The 3.5-second WinHTTP operation timeouts limit pending calls. A 45-second elapsed-time check runs between body reads. Shutdown joins the worker and can wait for an in-flight call or parser to return.

The catalogue limit is 16 MiB and 100,000 rows. Downloaded files are limited to 128 MiB. An install requires an SSPM with playable notes and recognized embedded music. The chart parser checks structure and audio signatures. Redot performs the full audio decode at playback. A validated file is staged as a unique sibling and renamed to `maps/online-<id>.sspm` without replacing existing work. No archive is extracted and no code from the service is executed. New versions require a free destination name.

## Verification scope

A static Nim check passed with the embedded metadata and Discover controls in place. Runtime browsing, refresh and download behavior remain unverified in this revision.
