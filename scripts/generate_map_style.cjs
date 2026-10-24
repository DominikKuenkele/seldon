// Writes frontend/assets/map/style_<lang>.json from @protomaps/basemaps (`task fe:gen-map-style`).
// The whole world comes at low zoom without labels; Germany draws on top in full.
// `{map}` stands for the map server's address, which the app fills in.
const fs = require("fs");
const path = require("path");
const { createRequire } = require("module");

const { layers, namedFlavor } = createRequire(path.join(process.cwd(), "/"))(
  "@protomaps/basemaps",
);

const flavor = namedFlavor("light");
const out = path.join(__dirname, "..", "frontend", "assets", "map");
fs.mkdirSync(out, { recursive: true });

for (const lang of ["de", "en"]) {
  const world = layers("world", flavor).map((layer) => ({
    ...layer,
    id: `world_${layer.id}`,
  }));
  const germany = layers("germany", flavor, { lang }).filter(
    (layer) => layer.type !== "background",
  );
  const style = {
    version: 8,
    sources: {
      world: {
        type: "vector",
        tiles: ["{map}/tiles/planet-z6/{z}/{x}/{y}.mvt"],
        maxzoom: 6,
      },
      germany: {
        type: "vector",
        tiles: ["{map}/tiles/germany/{z}/{x}/{y}.mvt"],
        maxzoom: 15,
      },
    },
    glyphs: "{map}/map/fonts/{fontstack}/{range}.pbf",
    sprite: "{map}/map/sprites/v4/light",
    layers: [...world, ...germany],
  };
  fs.writeFileSync(path.join(out, `style_${lang}.json`), JSON.stringify(style));
}
