# Optional map catalogue

No catalogue host ships with Sylphia. The library and game work offline. To use a service you trust, create `catalog_url.txt` in the Sylphia user directory. Put one direct HTTPS URL to a JSON catalogue in that file. Refresh explicitly to contact that service. Opening the page reads the last valid local cache. Removing the URL file disables refresh and installation while leaving the saved list available.

Windows handles TLS and certificate verification through WinHTTP. URLs must use HTTPS on the default port and a DNS name. Use plain ASCII or punycode for hostnames and percent-encode spaces. Redirects, cookies, automatic authentication, alternate ports, numeric IP addresses, fragments and embedded credentials are disabled. The catalogue can point to separate download hosts. Only install entries from trusted services. No personal best, profile, replay or machine identifier is included in requests.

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

The cache is plain JSON at `catalog_cache.json` in the Sylphia user directory. A failed refresh leaves the previous cache intact. To view a list without network access, place a compatible JSON document at this path. This cache is separate from the previous project's wrapped response cache. Downloads require the URL configuration even when viewing a cached list.

## Installation and limits

A single background worker handles catalogue and install requests. It accepts a direct HTTP 200 response, reads bounded chunks and checks cancellation between operations. The 3.5-second WinHTTP operation timeouts limit pending calls. A 45-second elapsed-time check runs between body reads. Shutdown joins the worker and can wait for an in-flight call or parser to return.

The catalogue limit is 16 MiB and 100,000 rows. Downloaded files are limited to 128 MiB. An install requires an SSPM with playable notes and recognized embedded music. The chart parser checks structure and audio signatures. Redot performs the full audio decode at playback. A validated file is staged as a unique sibling and renamed to `maps/online-<id>.sspm` without replacing existing work. No archive is extracted and no code from the service is executed. New versions require a free destination name.

## Validation

Run `nim c -r -d:release tests/test_catalog.nim` from the fork root. The offline suite checks URL constraints, catalogue schema and bounds, SSPM validation, optional hashes, conflicts, worker lifecycle, cancellation and cache fallback. The suite does not contact a public server. Live HTTPS delivery still requires a configured deployment endpoint and a manual end-to-end check.
