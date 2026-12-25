# Panel refresh measurements

Development measurements on Apple M6, 75 Hz, 500 × 640 pt compact panel. The comparison covers the list optimization before packaging 1.4.0. It measures a transparent test panel with simulated records, layout and layer submission. Each group used 40 post-insert refreshes. P95 excludes SQLite insertion, input delivery and physical display time.

| Synthetic history | Earlier P95 | Optimized P95 |
|---|---:|---:|
| 200 short texts | 40.55 ms | 19.92 ms |
| 1,000 long texts | 49.65 ms | 24.14 ms |
| 1,000 mixed, 25% images | 85.35 ms | 24.74 ms |
| 200 images | 40.03 ms | 22.73 ms |

Offsets changed by over 100 pt in 23 of 160 refreshes before the change and zero afterward. These single-run measurements do not establish frame rate or guarantee responsiveness. Refresh still sometimes exceeds the 13.33 ms frame interval.
