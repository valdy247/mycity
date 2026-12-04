# Procedural VAT adapter used by the isolated laboratory

This is test support, not a replacement for the main game's character system.
It does not install an editor plugin, register globals, write saves or modify
the imported character asset. It needs a real renderer and an initialized,
registered skin; headless baking is explicitly refused.

## Existing implementations used

The procedural baker adapts the seek/wait/skeleton-snapshot/texture generation
flow of **Galamil Games' Godot Vertex Animation Plugin** (MIT, copyright 2026):

- Repository: https://github.com/GalamilGames/godot-vertex-animation-plugin
- Pinned commit: `3f423c6b7aa2897b7d7b24e710e482dd85ac3120`
- Source: `addons/vertex_animation_plugin/scripts/editor/vertex_animation_generator.gd`
- Unmodified source and license: `third_party/galamil/`.

Playback adapts the per-instance clip metadata and interpolated texture fetch
of **Antz' Godot Vertex Animation Textures Plugin** (MIT, copyright 2024):

- Repository: https://github.com/antzGames/Godot_Vertex_Animation_Textures_Plugin
- Pinned commit: `99ca132d77b98b6d1451ac24aa974d71ff21aba7`
- Source: `addons/godot_vat/shaders/vat_multiple_anims.gdshader`
- Unmodified source and license: `third_party/antz/`.

These are an adapter and controlled material variant of those implementations,
not a test of their unmodified editor workflows or their published benchmarks.
The project's current GLB has no AnimationPlayer clips, so the laboratory's
deterministic pose callback replaces Galamil's AnimationPlayer.seek().

## Deliberate adaptations

- Independent textures for each original surface preserve its UV1, material,
  indexed topology and normal map; there is no mesh/texture atlas or decimation.
- Positions are stored directly in actor-local Godot coordinates. The source
  mount and mesh transforms are included each sampled frame. No Blender axis
  conversion is applied.
- Positions, normals and tangents/handedness all use **RGBA32F**, with nearest
  sampling and no mipmaps. This avoids baked-normal quantization and the
  arbitrary tangent reconstruction of the original Antz shader; it spends
  extra memory/bandwidth deliberately, and the experiment must measure that.
- Signed floating point normals are kept directly rather than remapped to RGB8.
- A controlled `lab_time` uniform replaces shader TIME so screenshots, rig and
  VAT can be placed at exactly the same animation time.
- The actual tested worker has opaque, double-sided StandardMaterial3D PBR
  surfaces. The adapter copies albedo and normal textures, UV mapping,
  roughness/metallic channels, normal scale, specular and vertex-color flags.
  Unsupported transparency, single-sided, unshaded, emission, AO or triplanar
  materials are refused instead of silently approximated. This is not a
  general converter for every BaseMaterial3D feature.
- `rig_control` uses the same fragment shader with deformation disabled,
  while the harness also measures original materials separately. Thus any
  material-conversion difference can be seen instead of mistaken for a VAT
  optimization.

## API

`await Baker.bake(human, actor, config)` accepts:

```gdscript
{
    "fps": 30.0,
    "duration": 2.0,
    "clips": ["walk", "idle"],
    "pose_callable": Callable # (time_seconds, clip_name), deterministic
}
```

The actor must be StreetPerson-compatible and the human an initialized
DanielHumanoid. Processing is disabled while baking, then the original
process state, actor pivots, rig poses, gait state and mount are restored.
The function awaits process/frame_post_draw after posing and performs all
GPU readbacks **outside every measurement window**.

The returned dictionary contains `surfaces`, `clips`, `fps`, total `frames`,
`vertices`, nominal `texture_bytes`, `validation`, and `bake_ms`. An `error`
key means the experiment must stop, not benchmark a fallback. Each surface
contains its unskinned ArrayMesh, ShaderMaterial, three ImageTextures, union
bounds and identity actor-local transform. The `position_image`,
`normal_image` and `tangent_image` CPU authoring copies can be removed after
validation by `Baker.release_cpu_images(data)`.

`Baker.create_instances(data,parent,transforms,clips,phases)` returns an
`Array[MultiMeshInstance3D]`, one direct child per original surface.
Transforms are actor placements. Phases are seconds. Instance metadata is:

```text
INSTANCE_CUSTOM.r = time offset in seconds
INSTANCE_CUSTOM.g = first clip frame
INSTANCE_CUSTOM.b = number of frames in this clip
INSTANCE_CUSTOM.a = unused (1)
```

The MultiMesh also allocates its color buffer and sets every instance to
`Color.WHITE`. This explicitly preserves the neutral instance multiplier for
materials using vertex colors. On this Compatibility/Intel path, leaving
`use_colors=false` made the head's COLOR-dependent albedo black even though
its source vertex colors and UVs were correct. The original mesh vertex
colors remain intact; this does not disable or replace their material feature.

This was confirmed by the third GL validation on the Intel UHD: the head ROI
image-error metric fell from `0.12546` to `0.01814` after assigning neutral
white instance colors, and the image gate passed with zero engine errors.
The earlier failure also appeared in the unlit albedo diagnostic; unit
normals/tangents, source-versus-baked UVs, indices and mesh colors already
matched. Thus matching baked data alone was insufficient to validate the
MultiMesh draw path. No performance result from the black-head state is used.

`Baker.set_time(data,seconds)` updates the shared clock once per material.
`apply_reference_materials(human)` applies instance overrides and returns a
record accepted by `restore_reference_materials(record)`.

## Validation and limits

After baking, eight independent poses are requested again (four per clip).
New skeleton snapshots are compared to the **uploaded ImageTexture readback**
at the matching rows, for every vertex, position, normal and tangent. Stored
UV2 values must address their own exact column. The walk must move by more
than 1 cm from the initial pose, preventing a false benchmark of static data.
An error above 0.1 mm in keyframe positions or 0.001 in normal/tangent vector
length difference rejects the bake. The harness must also review fixed-time
screenshots: keyframe data checks alone do not validate the shader draw path.

Linear interpolation of deformed vertices is not the same operation as
interpolating a skeleton. Keyframe equality does not promise equality between
samples, foot locking, contacts, facial blendshapes or arbitrary interaction.
There is no inter-clip blend, IK or ragdoll in VAT playback. The hybrid retains
real rigs for nearby/interactive actors. The copied VAT code does not remove
navigation, collision, social or traffic work from the game.

`texture_bytes = vertices × total_frames × 16 × 3` is the uncompressed nominal
size of the three RGBA32F texture payloads, shared by all six instances.
It is not a measured VRAM total. Authoring Images, validation copies, meshes,
materials and driver allocations can increase RAM/VRAM beyond that figure.
The runtime experiment should discard CPU authoring Images before sampling
and report actual memory monitors separately with their limitations.
