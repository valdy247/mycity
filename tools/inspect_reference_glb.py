import bpy, bmesh, json
from pathlib import Path
from mathutils import Vector

SOURCE = Path(r'C:\Users\valdy\Downloads\glbscene_All_camFalse_meshTrue_blackTrue_whiteFalse.glb')
OUT = Path(r'C:\mycity-review\solid-reference')
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(SOURCE))
objects = [o for o in bpy.context.scene.objects if o.type == 'MESH']
report = []
for o in objects:
    bm = bmesh.new()
    bm.from_mesh(o.data)
    report.append(dict(name=o.name, vertices=len(bm.verts), faces=len(bm.faces), boundary_edges=sum(e.is_boundary for e in bm.edges), nonmanifold_edges=sum(not e.is_manifold for e in bm.edges)))
    bm.free()
points = [o.matrix_world @ Vector(v) for o in objects for v in o.bound_box]
low = Vector(tuple(min(v[i] for v in points) for i in range(3)))
high = Vector(tuple(max(v[i] for v in points) for i in range(3)))
center = (low + high) * .5
span = max(high-low)
(OUT/'inspection.json').write_text(json.dumps(dict(meshes=report, low=list(low), high=list(high)), indent=2))
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'reference_inspected.blend'))
scene = bpy.context.scene
scene.render.engine = 'BLENDER_WORKBENCH'
scene.display.shading.light = 'STUDIO'
scene.display.shading.color_type = 'VERTEX'
scene.display.shading.show_shadows = False
scene.display.shading.show_cavity = True
scene.display.shading.background_type = 'WORLD'
scene.world = bpy.data.worlds.new('ReviewWorld')
scene.world.color = (.13,.13,.13)
scene.render.resolution_x = 1000
scene.render.resolution_y = 750
scene.render.resolution_percentage = 100
for name, direction in [('front',(0,-1,.22)),('oblique',(.8,-1,.6)),('back',(0,1,.4))]:
    data = bpy.data.cameras.new(name)
    camera = bpy.data.objects.new(name,data)
    scene.collection.objects.link(camera)
    camera.location = center + Vector(direction).normalized()*span*1.7
    camera.rotation_euler = (center-camera.location).to_track_quat('-Z','Y').to_euler()
    data.type = 'ORTHO'
    data.ortho_scale = span*1.2
    data.clip_end = span*10
    scene.camera = camera
    scene.render.filepath = str(OUT/(name+'.png'))
    bpy.ops.render.render(write_still=True)
(OUT/'done.txt').write_text('inspection and renders completed')
