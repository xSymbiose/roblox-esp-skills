# ESP Glossary

The words ESP and visuals designers use, and what they mean in these skills. Use them in code, settings, UI labels and reviews, so a setting is called what players already call it.

## Elements

| Term | Also called | Meaning |
| --- | --- | --- |
| Box ESP | 2D box, static box | Rectangle around the target, upright, from head top to feet |
| Dynamic box | Bounding box ESP | Box from the projected extents of the model, follows its real shape |
| Corner box | Cornered box | Only the four corners of the box, arms as a ratio of the side |
| 3D box | Cube ESP | The 8 corners of the oriented extents, 12 edges |
| Inline | | The colored 1px line of a box or bar |
| Outline | Border | The black line around the inline, 1px each side |
| Fill | Box fill, filled box | Translucent background inside the box |
| Glow | Bloom | A soft halo behind the box (9-slice image); costly, off by default |
| Chams | Highlights, glow chams | The model itself tinted through walls (Highlight), with fill and outline |
| Visible chams / hidden chams | Vis chams, XQZ | Two colors, one for the occluded part and one for the visible part |
| Skeleton | Bones | Lines between the character's parts |
| Head dot | Head circle | A circle on the head |
| View angle | Look line, view direction | A short line from the head along the look vector |
| Snaplines | Tracers, lines | A line from a screen origin (bottom, center, mouse) to the target |
| OOF arrows | Out-of-FOV arrows, off-screen indicators | Arrows on a ring around the center pointing at targets off screen |
| Radar | Minimap | 2D top-down view of nearby targets around the player |
| Health bar | HP bar | Vertical bar left of the box, filled by health ratio |
| Armor bar | Shield bar | Second bar, usually under the box |
| Name tag | Name | Display name or username above the box |
| Distance | Range | Studs or meters under the box |
| Weapon | Held item, tool | Equipped tool name or icon under the box |
| Flags | Status flags, tags | Short state words right of the box (moving, in air, reloading) |
| Text stack | Info stack | The ordered lines above and below the box |

## Behavior

| Term | Meaning |
| --- | --- |
| Team check | Hide teammates |
| Vis check | Visible check, whether there is line of sight (raycast) to the target |
| Render distance | Max distance; beyond it nothing is drawn |
| Distance fade | Opacity falls near the render distance instead of popping |
| Death fade / leave fade | The target fades out when it dies or leaves |
| Dormant | A target the client stopped receiving (streamed out), drawn faded at its last known position or hidden |
| LOD | Level of detail, fewer elements on far targets |
| Cap | Maximum count of an element (31 chams by design, 8 OOF arrows) |
| Priority | Which targets get capped elements first (nearest, lowest health) |
| Self ESP | ESP on the local player (for previews) |
| Preview | A static ESP shown in the menu on a mannequin, to tune the look |
| Panic key | Unloads everything at once |

## Rendering

| Term | Meaning |
| --- | --- |
| Render loop | The one per-frame function that draws all targets |
| Slow tick | The throttled update (8 to 15 Hz) for text, health, checks |
| Compare cache | Shadow values so a property is written only when it changes |
| Pixel grid | Whole-pixel viewport coordinates |
| Pixel snapping | Rounding to the grid, once, at the end |
| Subpixel | A coordinate between two pixels; renders soft |
| Anti-aliasing | Soft edge pixels on diagonal lines; correct on diagonals, a bug on 1px axis lines |
| Stroke alignment | Inside, centered or outside the rect |
| Z-order | Draw order of fill, outline, inline, text |
| Opacity / alpha | 1 visible, 0 invisible (Drawing `Transparency` is opacity) |
| Jitter | A 1px flip between frames on a slow target |
| Hysteresis | A threshold that stops jitter, so a value changes only on a real move |
| Culling | Skipping targets that cannot be seen before doing work for them |
| Near plane | The plane just in front of the camera; points behind it project mirrored |

## Design

| Term | Meaning |
| --- | --- |
| Visual hierarchy | What the eye reads first: box, then name, then the rest |
| Legibility | Text readable in a glance, from size, outline and contrast |
| Contrast | Difference between an element and the scene behind it |
| Accent | The one color that stands out (chams, one highlight) |
| Neutral | The default color of boxes and lines (near white) |
| State color | A color that means something, such as visible, friend or low health |
| Secondary text | Distance, weapon and flags, dimmer than the name |
| Padding | Fixed space in pixels between the box and each element |
| Density | How much is on screen at once, what LOD and caps control |
| Clutter | Elements that do not answer a question the player has |
| Theme | A preset of colors, fonts and styles, applied without changing features |

## Pixel and Stroke

| Term | Meaning |
| --- | --- |
| Pixel grid | The whole-pixel lattice each coordinate is rounded onto |
| Snapping | Rounding a coordinate to the grid once, after all math |
| Sub-pixel | A coordinate between two pixels; the stroke spreads over both at half intensity (soft, gray) |
| Stroke weight | The thickness of a line in pixels; odd weights only for centered strokes |
| Inline | The colored stroke of a box |
| Keyline / outline | The black stroke under the inline, the same width on both sides |
| 1-3-1 stroke | 1 px black, 1 px color, 1 px black, an inline of 1 over an outline of 3 |
| Edge | Pixels from the rect to the outline's outer pixel; gutters are measured from it |
| Gutter | The empty pixels between two elements (box and bar, box and text) |
| Flush | Two elements sharing an edge with no gap (the bar background and the box outline rows) |
| Symmetric box | Equal pixels left and right of a whole-pixel center, from an even width |
| Hysteresis | Changing a size only after a real move, so it does not breathe by 1 px |
| Anti-aliasing (AA) | Blended edge pixels; correct on diagonals, a defect on axis-aligned strokes |
| Hairline | A 1 px stroke |
| Shimmer | A pattern or edge flickering as it moves, from aliasing (no mipmaps, sub-pixel motion) |
| Pixel audit | The automatic check of each box in a lossless capture (`pixel-audit.py`) |

## Chams

| Term | Meaning |
| --- | --- |
| Chams | The body drawn in a flat or styled color, usually through walls |
| Fill / rim | The body's inside color / its silhouette edge |
| Silhouette | The body's outline on screen, which chams must match to the pixel |
| Through walls / occluded | Drawn over everything / only where seen |
| Split chams | Visible parts one color, hidden parts another |
| Two-tone | Two colors split at a height of the body |
| Flow | Colors or a pattern moving along the body over time |
| Pattern | A tiling image (lava, waves, veins, nebula, cells) laid on the body |
| Churn | Two copies of a pattern flowing against each other, so it boils instead of sliding |
| Halo / glow | A soft light outside the silhouette |
| Rim shell | A see-through body with bright edges (ForceField) |
| Ghost | An invisible copy of the body used to carry a second effect |
| Preset | A named, complete look that can be applied as is or varied |
| LOD | Level of detail, less (no pattern, no skeleton) when a target is small on screen |
| Overdraw | Pixels drawn several times per frame, as with stacked full-screen viewports; the main cause of chams stutter |
