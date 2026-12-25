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

## Checks

Run from the project root with Godot 4.7.2. The headless check verifies tier changes, material binding, reflection registration and culling. It cannot test GPU shader output or measure laptop performance.

```sh
godot --headless --import
godot --headless --fixed-fps 60 -s tools/tracks/surface_check.gd
godot --rendering-method forward_plus -- --perf --track=0 --gfx=2
godot --rendering-method gl_compatibility -- --perf --track=0 --gfx=1
```

To regenerate the pavement map, run `python3 tools/tracks/surface/bake.py` with NumPy and Pillow, then reimport. Keep the texture linear with mipmaps and lossless compression. Normal-map compression would discard the two material channels.
