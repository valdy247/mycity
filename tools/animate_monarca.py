"""Bake lightweight native idle/walk clips for the Monarca pilot in Blender.

Run with blender-launcher.exe --background --python this_file. The builder
writes its own report because Windows Store launchers detach stdout.
"""
import json
import math
import pathlib
import sys
import traceback

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = pathlib.Path(__file__).resolve().parents[1]
WORK = pathlib.Path('C:/mycity-review/human-mobile-pilot')
OUT = ROOT / 'game/characters/monarca/monarca_mobile.glb'
SOURCE_BLEND = ROOT / 'assets/characters/monarca/monarca_source.blend'
REPORT = WORK / 'animation_build_report.json'
if '--dry-run' in sys.argv:
    OUT = WORK / 'monarca_animation_draft.glb'
    SOURCE_BLEND = WORK / 'monarca_animation_draft.blend'
    REPORT = WORK / 'animation_draft_report.json'
UP = Vector((0, 0, 1))


def main():
    bpy.ops.wm.open_mainfile(filepath=str(WORK / 'monarca_geometry.blend'))
    arm = next(obj for obj in bpy.context.scene.objects if obj.type == 'ARMATURE')
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
    body_names = {'Hips', 'Spine', 'Chest', 'UpperChest', 'Neck', 'Head'}
    for side in ('Left', 'Right'):
        body_names.update(side + part for part in ('Shoulder', 'Arm', 'ForeArm', 'Hand', 'UpLeg', 'Leg', 'Foot', 'ToeBase'))
    raw = (ROOT / 'game/characters/local/airport_male_16.glb').read_bytes()
    length = int.from_bytes(raw[12:16], 'little')
    original = json.loads(raw[20:20 + length])
    finger_names = {original['nodes'][entry['node']]['name'] for entry in original['extensions']['VRM']['humanoid']['humanBones'] if 'Thumb' in entry['bone'] or any(name in entry['bone'] for name in ('Index', 'Middle', 'Ring', 'Little'))}
    keep = (body_names | finger_names) & set(arm.data.bones.keys())
    missing = body_names - keep
    if missing:
        raise RuntimeError('Missing canonical joints: ' + ', '.join(sorted(missing)))
    removed = [bone.name for bone in arm.data.bones if bone.name not in keep]
    destination = {}
    for name in removed:
        parent = arm.data.bones[name].parent
        while parent and parent.name not in keep:
            parent = parent.parent
        destination[name] = parent.name if parent else 'Hips'
    for obj in meshes:
        for name in removed:
            group = obj.vertex_groups.get(name)
            if group is None:
                continue
            target = obj.vertex_groups.get(destination[name]) or obj.vertex_groups.new(name=destination[name])
            weights = [(v.index, entry.weight) for v in obj.data.vertices for entry in v.groups if entry.group == group.index and entry.weight > 0]
            for index, weight in weights:
                target.add([index], weight, 'ADD')
            obj.vertex_groups.remove(group)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for bone in arm.data.edit_bones:
        if bone.name not in keep:
            continue
        parent = bone.parent
        while parent and parent.name not in keep:
            parent = parent.parent
        bone.use_connect = False
        bone.parent = parent
    for name in removed:
        arm.data.edit_bones.remove(arm.data.edit_bones[name])
    bpy.ops.object.mode_set(mode='OBJECT')
    bpy.context.view_layer.update()
    rest_world = {bone.name: arm.matrix_world @ bone.matrix_local for bone in arm.data.bones}
    heads = {name: matrix.translation.copy() for name, matrix in rest_world.items()}
    forward = ((heads['LeftToeBase'] - heads['LeftFoot']) + (heads['RightToeBase'] - heads['RightFoot']))
    forward.z = 0
    forward.normalize()
    side_axis = forward.cross(UP).normalized()
    left_axis = heads['LeftUpLeg']-heads['RightUpLeg']
    left_axis.z = 0
    left_axis.normalize()
    rest_vectors = {}
    for side in ('Left', 'Right'):
        for name, child in ((side+'Arm', side+'ForeArm'), (side+'ForeArm', side+'Hand'), (side+'UpLeg', side+'Leg'), (side+'Leg', side+'Foot')):
            rest_vectors[name] = (heads[child] - heads[name]).normalized()
    inv_arm = arm.matrix_world.inverted()

    def current_head(name):
        return (arm.matrix_world @ arm.pose.bones[name].matrix).translation

    def set_world(name, point, rotation):
        matrix = Matrix.LocRotScale(point, rotation, rest_world[name].to_scale())
        arm.pose.bones[name].matrix = inv_arm @ matrix
        bpy.context.view_layer.update()

    def aim(name, point, direction):
        rotation = rest_vectors[name].rotation_difference(direction.normalized()) @ rest_world[name].to_quaternion()
        set_world(name, point, rotation)

    def rotate_world(name, axis, angle):
        if name not in arm.pose.bones:
            return
        world = arm.matrix_world @ arm.pose.bones[name].matrix
        set_world(name, world.translation, Quaternion(axis, angle) @ world.to_quaternion())

    lengths = {}
    for side in ('Left', 'Right'):
        lengths[side] = ((heads[side+'Leg']-heads[side+'UpLeg']).length, (heads[side+'Foot']-heads[side+'Leg']).length)
    if arm.animation_data:
        arm.animation_data_clear()
    arm.animation_data_create()
    for bone in arm.pose.bones:
        bone.rotation_mode = 'QUATERNION'
    actions = []
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.frame_start = 0

    def frame_pose(phase, walking):
        for bone in arm.pose.bones:
            bone.location = (0, 0, 0)
            bone.rotation_quaternion = Quaternion()
            bone.scale = (1, 1, 1)
        bpy.context.view_layer.update()
        targets = {}
        ceiling = .015
        for index, side in enumerate(('Left', 'Right')):
            leg_phase = (phase + index*.5) % 1.0
            x = lift = 0.0
            if walking:
                if leg_phase < .60:
                    x = .26 * (1.0 - 2.0*leg_phase/.60)
                else:
                    t = (leg_phase-.60)/.40
                    t = t*t*(3-2*t)
                    x = -.26 + .52*t
                    lift = .095*math.sin(math.pi*(leg_phase-.60)/.40)
            target = heads[side+'Foot'] + forward*x + UP*lift
            targets[side] = target
            if walking:
                hip = heads[side+'UpLeg']
                horizontal = target-hip
                horizontal.z = 0
                reach = sum(lengths[side])-.004
                allowable = target.z + math.sqrt(max(.01, reach*reach-horizontal.length_squared)) - hip.z
                ceiling = min(ceiling, allowable)
        body_shift = max(-.07, ceiling) if walking else 0.0
        set_world('Hips', heads['Hips']+UP*body_shift, rest_world['Hips'].to_quaternion())
        for side in ('Left', 'Right'):
            hip = current_head(side+'UpLeg')
            target = targets[side]
            thigh, shin = lengths[side]
            delta = target-hip
            distance = min(delta.length, thigh+shin-.0005)
            direction = delta.normalized()
            along = (thigh*thigh-shin*shin+distance*distance)/(2*distance)
            height = math.sqrt(max(0.0, thigh*thigh-along*along))
            bend = (forward-direction*forward.dot(direction)).normalized()
            knee = hip+direction*along+bend*height
            aim(side+'UpLeg', hip, knee-hip)
            aim(side+'Leg', knee, target-knee)
            set_world(side+'Foot', target, rest_world[side+'Foot'].to_quaternion())
        breath = math.sin(phase*2*math.pi)
        rotate_world('Spine', side_axis, math.radians(1.6 if walking else .35*breath))
        rotate_world('UpperChest', UP, math.radians(1.25*breath if walking else .25*breath))
        rotate_world('Head', side_axis, math.radians(.25*breath))
        for index, side in enumerate(('Left', 'Right')):
            sign = 1 if index==0 else -1
            swing = math.sin(phase*2*math.pi+index*math.pi)*.20 if walking else .02*breath
            direction = (-UP + forward*swing + left_axis*sign*.11).normalized()
            aim(side+'Arm', current_head(side+'Arm'), direction)
            direction = (-UP + forward*(.12+swing*.65)+left_axis*sign*.06).normalized()
            aim(side+'ForeArm', current_head(side+'ForeArm'), direction)
            # A fixed light curl gives relaxed fingers without facial rigs or
            # runtime IK. All transforms are baked into ordinary keyframes.
            prefix = 'Bip01 '+('L' if side=='Left' else 'R')+' Finger'
            hand = current_head(side+'Hand')
            if prefix+'1' in arm.pose.bones and prefix+'4' in arm.pose.bones:
                index_head = current_head(prefix+'1')
                little_head = current_head(prefix+'4')
                long_axis = ((index_head+little_head)*.5-hand).normalized()
                across = (little_head-index_head).normalized()
                palm = long_axis.cross(across).normalized()
                curl_axis = long_axis.cross(palm).normalized()
                for finger in range(5):
                    for suffix, angle in (('',.20), ('1',.28), ('2',.14)):
                        name = prefix+str(finger)+suffix
                        rotate_world(name,curl_axis,angle*(.6 if finger==0 else 1.0))

    for name, frames, walking in (('Quieto',72,False), ('Caminar',30,True)):
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        arm.animation_data.action = action
        scene.frame_end = frames
        for frame in range(frames+1):
            scene.frame_set(frame)
            frame_pose((frame/frames) % 1.0, walking)
            for bone in arm.pose.bones:
                bone.keyframe_insert(data_path='location', frame=frame, group=bone.name)
                bone.keyframe_insert(data_path='rotation_quaternion', frame=frame, group=bone.name)
        actions.append(action)
    arm.animation_data.action = actions[0]
    scene.frame_start, scene.frame_end = 0, 72
    scene.frame_set(0)
    # Source faces Blender +Y; glTF/Godot should face +Z after Y-up export.
    existing_roots = [obj for obj in scene.objects if obj.parent is None]
    root = bpy.data.objects.new('Monarca', None)
    scene.collection.objects.link(root)
    for obj in existing_roots:
        world = obj.matrix_world.copy()
        obj.parent = root
        obj.matrix_world = world
    yaw = math.atan2(forward.y,forward.x) - (-math.pi/2)
    root.rotation_euler.z = -yaw
    bpy.context.view_layer.update()
    for obj in scene.objects:
        obj.select_set(obj.type in {'MESH','ARMATURE','EMPTY'})
    OUT.parent.mkdir(parents=True, exist_ok=True)
    SOURCE_BLEND.parent.mkdir(parents=True, exist_ok=True)
    # Materialize edited pixels in fresh images. Imported packed images may
    # retain their original encoded payload after scale()/pixel edits; the
    # exporter can otherwise reuse that stale 2048px JPEG instead of our atlas.
    frozen_images = {}
    texture_dir = OUT.parent / 'textures'
    texture_dir.mkdir(parents=True, exist_ok=True)
    for obj in scene.objects:
        if obj.type != 'MESH':
            continue
        for material in obj.data.materials:
            if not material or not material.use_nodes:
                continue
            for node in material.node_tree.nodes:
                if node.type != 'TEX_IMAGE' or not node.image:
                    continue
                source = node.image
                if source.name not in frozen_images:
                    # The geometry pass saves its authored atlas before the
                    # stale packed source can be reloaded by the .blend file.
                    authored = ROOT / 'game/characters/monarca/textures' / (
                        'body.png' if material.name == 'MonarcaBody' else 'head.png')
                    pixels_source = bpy.data.images.load(str(authored), check_existing=False)
                    image = bpy.data.images.new(source.name + '_Runtime',
                        width=pixels_source.size[0], height=pixels_source.size[1], alpha=False)
                    image.colorspace_settings.name = pixels_source.colorspace_settings.name
                    image.pixels[:] = pixels_source.pixels[:]
                    if tuple(image.size) != (1024, 1024):
                        image.scale(1024, 1024)
                    image.file_format = 'PNG'
                    image.filepath_raw = str(texture_dir / (material.name + '_runtime.png'))
                    image.save()
                    image.pack()
                    frozen_images[source.name] = image
                node.image = frozen_images[source.name]
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE_BLEND))
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', use_selection=True,
        export_animations=True, export_animation_mode='ACTIONS', export_force_sampling=True,
        export_frame_range=False, export_frame_step=1, export_optimize_animation_size=True,
        export_skins=True, export_influence_nb=4, export_all_influences=False,
        export_morph=False, export_morph_animation=False, export_lights=False, export_cameras=False,
        export_image_format='AUTO', export_tangents=False,
        export_vertex_color='NAME', export_vertex_color_name='COLOR_0',
        export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True,
        export_yup=True)
    REPORT.write_text(json.dumps({'status':'ok','path':str(OUT),'bytes':OUT.stat().st_size,
        'bones':len(arm.data.bones),'removed_bones':removed,'actions':[a.name for a in actions],
        'source_forward':list(forward),'fps':30,'blend':str(SOURCE_BLEND)},indent=2),encoding='utf8')


try:
    main()
except Exception:
    WORK.mkdir(parents=True,exist_ok=True)
    REPORT.write_text(json.dumps({'status':'error','traceback':traceback.format_exc()},indent=2),encoding='utf8')
    raise
