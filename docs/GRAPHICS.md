# Lighting and materials

Choose **High** for a laptop. It detects integrated GPUs and the Compatibility renderer automatically. **Low** also reduces the starting render scale to 80%. Select **Ultra** with the Forward+ renderer to enable the most expensive effects. The 60 FPS target is a budget of 16.7 ms per frame, and depends on the device and resolution.

| Feature | Implementation |
| --- | --- |
| Pavement | Procedural FastNoiseLite variation and a seamless linear map for the small stones. Red and green encode the normal in the road plane, blue carries roughness and alpha carries occlusion. The same map serves the circuit, Horizons and Starway roads. |
| Contact and rim light | Material occlusion on road and racers, baked model shading in the showroom and a Fresnel fabric rim. High on discrete Forward+ hardware and Ultra add screen-space ambient occlusion during races. |
| Drivers | Ultra adds a single-pass approximation of subsurface scattering on close-up faces. It integrates a five-tap Gaussian over local curvature, fading out between 5 and 16 metres. The default shader keeps soft wrap lighting. |
| Shadows and fog | Filtered directional shadows on all presets. Ultra adds angular contact shadows and near-field volumetric fog. Each course keeps control of its own distant haze and colour. |
| Water | Depth-dependent moving caustics in shallow water and on submerged dive lanes. Ultra reflects track scenery with a separate mirrored camera over horizontal water and ice. Curved dive ribbons keep their own wave shader. The reflection switches off underwater, below 85% dynamic resolution and after results. |
| Colour | ACES filmic tone mapping and thresholded glow keep highlights separate from the underlying colour grade. |

## Laptop path

`Game.light_gpu()` is true on the Compatibility (OpenGL) renderer and on integrated GPUs. On that path only:

| Change | Low | High |
| --- | --- | --- |
| Starting 3D resolution (the slow-frame guard still goes down to 60%) | 70% | 85% |
| Scattered scenery draw distance (`scripts/laptop_trim.gd`, ranged nodes only) | 50% | 70% |
| Mesh LOD threshold (`Viewport.mesh_lod_threshold`, default 1 px) | 4 px | 2 px |
| Directional shadow map / distance | 1024, 50 m, one map | 2048, 90 m |
| Glow | off | on |
| Daylight lens pass, boost edge blur, boost-pad point lights | off | off |

`project.godot` adds Intel `Iris(R) Plus Graphics` and `UHD Graphics` to Godot's `force_angle_on_devices` list, so those chips run the OpenGL renderer through ANGLE (Direct3D 11) on Windows. Discrete graphics on Forward+ keep the look described above.

`tools/lowend_frames.gd` times the renderer with the race frozen at 8 spots along the course, and `tools/lowend_census.gd` lists where the triangles, lights and memory go:

```sh
xvfb-run -a godot --rendering-method gl_compatibility --resolution 1280x720 -s tools/lowend_frames.gd -- --track=N --gfx=1
xvfb-run -a godot --rendering-method gl_compatibility --resolution 1280x720 -s tools/lowend_census.gd -- --track=N
```

## Checks

Run from the project root with Godot 4.7.2. The headless check verifies tier changes, material binding, reflection registration and culling. It cannot test GPU shader output or measure laptop performance.

```sh
godot --headless --import
godot --headless --fixed-fps 60 -s tools/tracks/surface_check.gd
godot --rendering-method forward_plus -- --perf --track=0 --gfx=2
godot --rendering-method gl_compatibility -- --perf --track=0 --gfx=1
```

To regenerate the pavement map, run `python3 tools/tracks/surface/bake.py` with NumPy and Pillow, then reimport. Keep the texture linear with mipmaps and lossless compression. Normal-map compression would discard the two material channels.

## Sunny daylight pass

`scripts/sunny_light.gd` (Dec 30) warms every daytime course on top of its own
theme: sunlight 45% toward a warm gold and 15% brighter, 25% more ambient fill so
shade stays soft and coloured, +0.06 exposure, +0.15 saturation, a warmer
highlight split tone and more vibrance in the grade LUT, a slightly warm far haze,
a deeper blue at the top of the sky and a wider shadow filter on High and Ultra.
How much it applies follows daylight (the sky's stars and the sun's strength), so
night and dusk courses are untouched. On Starway it is re-applied after the route's
own light grading. It only changes light and environment values: no extra passes,
so the laptop path costs the same.
