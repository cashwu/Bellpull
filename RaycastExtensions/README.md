# Credits

## Safari (`safari`)

The native commands preserve the original [MIT license](safari/LICENSE), [source revision](safari/source.json), command manifest and icons. Bellpull does not ship the JavaScript commands or the compiled Raycast SafariTabs helper.

## Speedtest (`speedtest`)

BellpullKit retains the [MIT](speedtest/LICENSE) extension’s [source](speedtest/source.json), manifest, icon and history format. No JavaScript or Ookla binary ships for these commands. Live testing is disabled pending license review.

## UUID Generator (`uuid-generator`)

The Swift implementation uses the original command manifest, icon and storage conventions. The [MIT license](uuid-generator/LICENSE) and [source revision](uuid-generator/source.json) remain here. The app ships no JavaScript for these commands.

## Image Modification (`sips`)

The native implementation retains the [MIT source](sips/LICENSE), manifest, icons, cwebp and Potrace. The bundled x86_64 Potrace requires Rosetta on Apple Silicon for SVG tracing. See [third-party notices and sources](sips/third-party/). JPEG XL encoding and SVG optimization use optional local cjxl and SVGO installations. Bellpull does not download tools or run the legacy JavaScript. The following credit is for the archived source assets.

- [PNGOUT](http://advsys.net/ken) by Ken Silverman, <http://advsys.net/ken>. macOS port by Jonathon Fowler, <http://www.jonof.id.au/kenutils.html>.
