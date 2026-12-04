"""Build an isolated, skinned Monarca geometry candidate from the local MIT base.

Run with the Microsoft Store Blender launcher in background mode. This script
never replaces the game's existing character assets and does not export a GLB.
"""
from pathlib import Path
import bpy
import json
import math
import traceback
import bmesh
import numpy as np
from mathutils import Vector, Matrix

ROOT = Path("C:/mycity")
WORK = Path("C:/mycity-review/human-mobile-pilot")
SOURCE = ROOT / "game/characters/local/airport_male_16.glb"
TEXTURES = ROOT / "game/characters/monarca/textures"
PALETTE_UV = (12.0 / 1024, 12.0 / 1024)
RENAME = {
    'Bip01 Pelvis': 'Hips', 'Bip01 Spine': 'Spine',
    'Bip01 Spine1': 'Chest', 'Bip01 Spine2': 'UpperChest',
    'Bip01 Neck': 'Neck', 'Bip01 Head': 'Head',
}
for old_side, side in [('L', 'Left'), ('R', 'Right')]:
    for old, new in [('Clavicle', 'Shoulder'), ('UpperArm', 'Arm'),
                     ('Forearm', 'ForeArm'), ('Hand', 'Hand'),
                     ('Thigh', 'UpLeg'), ('Calf', 'Leg'),
                     ('Foot', 'Foot'), ('Toe0', 'ToeBase')]:
        RENAME[f'Bip01 {old_side} {old}'] = side + new
ARM = None
BODY = None
BODY_MATERIAL = None
HEAD_MATERIAL = None
WORK.mkdir(parents=True, exist_ok=True)

# Authored from the supplied front/profile references, not a facial scan.
# Distances are metres in the original standing character's world space.
# Only existing vertices move; the UV map, skin weights and rig stay intact.
FACE_SHAPE = {
    'neck_fade': (1.525, 1.565),
    'cap_fade': (1.715, 1.750),
    'eye_height': 1.686,
    'lower_face_height_scale': .935,
    'face_width_gain': .035,
    'cheek_width_gain': .095,
    'cheek_height': 1.648,
    'cheek_height_radius': .037,
    'cheek_forward': .0018,
    'lower_cheek_width_gain': .055,
    'lower_cheek_height': 1.612,
    'lower_cheek_height_radius': .030,
    'jaw_width_gain': .070,
    'jaw_height': 1.585,
    'jaw_height_radius': .027,
    'nose_width_gain': .170,
    'nose_height': 1.649,
    'nose_tip_recede': .0030,
    'mouth_height': 1.618,
    'mouth_width_gain': .035,
    'lip_height_gain': .12,
    'lip_forward': .0012,
}


def smoothstep(low, high, value):
    value = max(0.0, min(1.0, (value-low)/(high-low)))
    return value*value*(3.0-2.0*value)


def bell(value, center, radius):
    return math.exp(-((value-center)/radius)**2)


def photo_face_displacement(point):
    """Continuous regional fit: rounder lower face, cheeks, nose and lips."""
    x, y, z = point
    params = FACE_SHAPE
    neck = smoothstep(*params['neck_fade'], z)
    cap = 1.0-smoothstep(*params['cap_fade'], z)
    front = smoothstep(-.035, .050, y)
    face = neck*cap
    cheek = bell(z, params['cheek_height'], params['cheek_height_radius'])
    lower_cheek = bell(z, params['lower_cheek_height'], params['lower_cheek_height_radius'])
    jaw = bell(z, params['jaw_height'], params['jaw_height_radius'])
    # Lower cheeks broaden most; the center line and upper cranium do not.
    lateral = smoothstep(.016, .047, abs(x))
    width = params['face_width_gain'] + front*lateral*(
        params['cheek_width_gain']*cheek + params['lower_cheek_width_gain']*lower_cheek +
        params['jaw_width_gain']*jaw)
    dx = x*width*face
    dy = params['cheek_forward']*cheek*bell(abs(x), .048, .023)*front*face
    dz = (params['eye_height']-z)*(1.0-params['lower_face_height_scale'])*face
    if z >= params['eye_height']:
        dz = 0.0
    # A wider alar/tip region and slightly reduced central projection avoid
    # the narrow pointed nose of the base model. The bridge fades smoothly.
    nose = bell(z, params['nose_height'], .015)*bell(x, 0.0, .024)*smoothstep(.109, .136, y)
    dx += x*params['nose_width_gain']*nose
    dy -= params['nose_tip_recede']*nose*bell(x, 0.0, .012)
    # The same field acts on the lips and the existing inner-mouth pieces;
    # no separate teeth translation or mouth-opening geometry is introduced.
    mouth = bell(z, params['mouth_height'], .013)*bell(x, 0.0, .039)*smoothstep(.060, .120, y)
    dx += x*params['mouth_width_gain']*mouth
    dy += params['lip_forward']*mouth
    dz += (z-params['mouth_height'])*params['lip_height_gain']*mouth
    return Vector((dx, dy, dz))


def fit_photo_face():
    """Move the source's existing head skin; keep each eyeball rigid."""
    head_faces = [poly for poly in BODY.data.polygons if poly.material_index==1]
    head_vertices = {index for poly in head_faces for index in poly.vertices}
    neighbors = {index:set() for index in head_vertices}
    for poly in head_faces:
        for index in poly.vertices:
            neighbors[index].update(poly.vertices)
    pending = set(head_vertices)
    components = []
    while pending:
        stack = [next(iter(pending))]
        component = set()
        while stack:
            index = stack.pop()
            if index in component:
                continue
            component.add(index)
            stack.extend(neighbors[index]-component)
        pending.difference_update(component)
        components.append(component)
    positions = {index:BODY.matrix_world @ BODY.data.vertices[index].co for index in head_vertices}
    eye_components = []
    eye_vertices = set()
    for component in components:
        center = sum((positions[index] for index in component),Vector())/len(component)
        # The local MIT source has one connected 73-vertex island per eye.
        # Bounds also identify it, so vertex-order changes cannot select lips.
        size = Vector(tuple(max(positions[index][axis] for index in component)-
            min(positions[index][axis] for index in component) for axis in range(3)))
        if 40 <= len(component) <= 100 and .020<abs(center.x)<.045 and 1.675<center.z<1.699 and size.z<.045:
            eye_components.append((component,center,photo_face_displacement(center)))
            eye_vertices.update(component)
    if len(eye_components)!=2:
        raise RuntimeError('Expected two rigid eye islands before fitting the face')
    inverse = BODY.matrix_world.inverted()
    displacements = []
    for index in sorted(head_vertices):
        point = positions[index]
        delta = photo_face_displacement(point)
        for component,center,eye_delta in eye_components:
            if index in component:
                delta = eye_delta.copy()
                break
            # Keep the eyelid opening aligned with the untranslated local
            # shape of its eyeball. Outside the orbit, blend into cheeks.
            if point.y>.080:
                distance = math.sqrt(((point.x-center.x)/.026)**2+
                    ((point.z-center.z)/.022)**2)
                orbit = 1.0-smoothstep(.55,1.35,distance)
                delta = delta.lerp(eye_delta,orbit)
        BODY.data.vertices[index].co = inverse @ (point+delta)
        displacements.append(delta.length)
    # The eye texture contains a brown iris fan, surrounded by white sclera.
    # Tint only the fan's CORNER colors. Keeping the adjacent faces white
    # avoids interpolating a brown vertex tint out across the sclera.
    iris_center = Vector((.2632,.06757))
    iris_radius = .019
    iris_color = (.35,.30,.26,1.0)
    uv = BODY.data.uv_layers.active
    color_layer = BODY.data.color_attributes.get('COLOR_0')
    iris_faces = 0
    tinted_vertices = set()
    if color_layer is not None:
        for poly in head_faces:
            if not all(index in eye_vertices for index in poly.vertices):
                continue
            if all((uv.data[index].uv-iris_center).length<=iris_radius for index in poly.loop_indices):
                for index in poly.loop_indices:
                    color_layer.data[index].color = iris_color
                tinted_vertices.update(poly.vertices)
                iris_faces += 1
    BODY.data.update()
    report = {
        'reference_set':'70155C3D-29C7-4498-9780-CD0A5D411BB1, eight user photos',
        'method':'continuous regional vertex fit; rigid eyeballs; photo approximation',
        'parameters':FACE_SHAPE,
        'head_vertices':len(head_vertices),
        'moved_vertices':sum(value>.000001 for value in displacements),
        'maximum_displacement_m':max(displacements),
        'mean_displacement_m':sum(displacements)/len(displacements),
        'rigid_eye_islands':[{'vertices':len(component),'center_before':list(center),
            'translation':list(delta)} for component,center,delta in eye_components],
        'iris_tint':{'uv_center':list(iris_center),'radius':iris_radius,
            'linear_color':iris_color,'faces':iris_faces,'vertices':len(tinted_vertices),
            'method':'flat corner colors on inner iris fan; adjacent sclera corners stay white'},
        'invariants':['No added/deleted vertices or faces','UV coordinates unchanged',
            'Vertex groups and bone rest transforms unchanged','Upper cranium under cap unchanged'],
    }
    (WORK/'face_shape_report.json').write_text(json.dumps(report,indent=2),encoding='utf8')
    BODY['face_fit_parameters'] = json.dumps(FACE_SHAPE,sort_keys=True)
    log('Photo face fit: '+str(report['moved_vertices'])+' vertices; max delta '+str(report['maximum_displacement_m']))

def log(message):
    with (WORK / "monarca_geometry_progress.log").open("a", encoding="utf8") as stream:
        stream.write(str(message) + "\n")

def inspect_source():
    records = []
    for obj in bpy.data.objects:
        record = {"name": obj.name, "type": obj.type, "matrix": [list(r) for r in obj.matrix_world]}
        if obj.type == 'MESH':
            pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
            record.update(vertices=len(pts), polygons=len(obj.data.polygons),
                minimum=[min(p[i] for p in pts) for i in range(3)],
                maximum=[max(p[i] for p in pts) for i in range(3)],
                materials=[m.name for m in obj.data.materials],
                groups=[g.name for g in obj.vertex_groups])
        if obj.type == 'ARMATURE':
            record['bones'] = [{"name": b.name, "head": list(obj.matrix_world @ b.head_local),
                "tail": list(obj.matrix_world @ b.tail_local), "parent": b.parent.name if b.parent else None}
                for b in obj.data.bones]
        records.append(record)
    (WORK / "monarca_source_geometry.json").write_text(json.dumps(records, indent=2), encoding="utf8")

def source_image(material):
    candidates = [n.image for n in material.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image]
    return next((i for i in candidates if 'color' in i.name.lower()), candidates[0])

def material(name, image):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    mat.diffuse_color = (1, 1, 1, 1)
    nodes = mat.node_tree.nodes
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value = .78
    bsdf.inputs['Metallic'].default_value = 0.0
    tex = nodes.new('ShaderNodeTexImage')
    tex.name = 'BaseColor_1024'
    tex.image = image
    color = nodes.new('ShaderNodeVertexColor')
    color.layer_name = 'COLOR_0'
    multiply = nodes.new('ShaderNodeMixRGB')
    multiply.blend_type = 'MULTIPLY'
    multiply.inputs[0].default_value = 1.0
    links = mat.node_tree.links
    links.new(tex.outputs['Color'], multiply.inputs[1])
    links.new(color.outputs['Color'], multiply.inputs[2])
    links.new(multiply.outputs['Color'], bsdf.inputs['Base Color'])
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    return mat

def colors(obj, value=(1, 1, 1, 1)):
    layer = obj.data.color_attributes.get('COLOR_0')
    if not layer:
        layer = obj.data.color_attributes.new(name='COLOR_0', type='FLOAT_COLOR', domain='CORNER')
    for item in layer.data:
        item.color = value
    obj.data.color_attributes.active_color = layer
    return layer

def mesh_object(name, world_vertices, faces, color, weights):
    inverse = ARM.matrix_world.inverted()
    data = bpy.data.meshes.new(name)
    data.from_pydata([inverse @ Vector(v) for v in world_vertices], [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.parent = ARM
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.matrix_basis = Matrix.Identity(4)
    obj.data.materials.append(BODY_MATERIAL)
    uv = data.uv_layers.new(name='UVMap')
    for item in uv.data:
        item.uv = PALETTE_UV
    colors(obj, color)
    for i, point in enumerate(world_vertices):
        assigned = weights(point) if callable(weights) else weights
        for bone, weight in assigned.items():
            if weight > .00001:
                group = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
                group.add([i], weight, 'REPLACE')
    modifier = obj.modifiers.new('MonarcaSkin', 'ARMATURE')
    modifier.object = ARM
    for poly in data.polygons:
        poly.use_smooth = True
    return obj

def box(name, center, size, color, bone, basis=None):
    center = Vector(center)
    basis = basis or Matrix.Identity(3)
    vertices = [center + basis @ Vector((x*size[0], y*size[1], z*size[2]))
                for x,y,z in [(-.5,-.5,-.5),(.5,-.5,-.5),(.5,.5,-.5),(-.5,.5,-.5),
                              (-.5,-.5,.5),(.5,-.5,.5),(.5,.5,.5),(-.5,.5,.5)]]
    return mesh_object(name, vertices, [(0,3,2,1),(4,5,6,7),(0,1,5,4),
        (1,2,6,5),(2,3,7,6),(3,0,4,7)], color, {bone:1})

def tube(name, path, radius, color, bone, sides=5, closed=False):
    path = [Vector(p) for p in path]
    verts = []
    for i, point in enumerate(path):
        previous = path[(i-1)%len(path)] if closed or i else path[0]
        following = path[(i+1)%len(path)] if closed or i<len(path)-1 else path[-1]
        tangent = (following-previous).normalized()
        up = Vector((0,0,1)) if abs(tangent.z)<.95 else Vector((1,0,0))
        a = tangent.cross(up).normalized()
        b = tangent.cross(a).normalized()
        for j in range(sides):
            theta = math.tau*j/sides
            verts.append(point + radius*(a*math.cos(theta)+b*math.sin(theta)))
    faces = []
    for i in range(len(path) if closed else len(path)-1):
        for j in range(sides):
            faces.append((i*sides+j, i*sides+(j+1)%sides,
                ((i+1)%len(path))*sides+(j+1)%sides, ((i+1)%len(path))*sides+j))
    if not closed:
        faces.extend([tuple(reversed(range(sides))),tuple((len(path)-1)*sides+j for j in range(sides))])
    return mesh_object(name, verts, faces, color, {bone:1})

def prepare_materials():
    global BODY_MATERIAL, HEAD_MATERIAL
    TEXTURES.mkdir(parents=True, exist_ok=True)
    source = source_image(BODY.data.materials[0])
    # Fresh storage prevents Blender from packing the imported, unedited JPEG
    # after resizing and painting the palette used by the shirt/accessories.
    body_image = bpy.data.images.new('MonarcaBodyAtlas1024',
        width=source.size[0],height=source.size[1],alpha=False)
    body_image.colorspace_settings.name = source.colorspace_settings.name
    body_image.pixels[:] = source.pixels[:]
    body_image.scale(1024,1024)
    pixels = np.empty(1024*1024*4, dtype=np.float32)
    body_image.pixels.foreach_get(pixels)
    pixels = pixels.reshape((1024,1024,4))
    # Technical UV palette packing, not generated artwork: this corner is
    # unused by the source body's triangles (40px guard, 24px white patch).
    pixels[:24,:24,:] = 1.0
    body_image.pixels.foreach_set(pixels.ravel())
    body_image.filepath_raw = str(TEXTURES / 'body.png')
    body_image.file_format = 'PNG'
    body_image.save()
    head_path = TEXTURES / 'head.png'
    head_image = bpy.data.images.load(str(head_path), check_existing=False) if head_path.exists() else source_image(BODY.data.materials[1]).copy()
    head_image.name = 'MonarcaHeadAtlas1024'
    head_image.scale(1024,1024)
    body_image.pack()
    head_image.pack()
    BODY_MATERIAL = material('MonarcaBody',body_image)
    HEAD_MATERIAL = material('MonarcaHead',head_image)
    return pixels

def canonical_rig():
    ARM.name = 'MonarcaRig'
    for obj in bpy.data.objects:
        if obj.type == 'MESH':
            for group in obj.vertex_groups:
                if group.name in RENAME:
                    group.name = RENAME[group.name]
    for old, new in RENAME.items():
        if old in ARM.data.bones:
            ARM.data.bones[old].name = new

def body_geometry(pixels):
    BODY.name = 'MonarcaBodyHead'
    BODY.shape_key_clear()
    # Cut the actual trouser mesh at both hem and ankle. Replacing this span
    # with a narrow calf avoids the silhouette of beige-painted long pants.
    bm = bmesh.new()
    bm.from_mesh(BODY.data)
    offset = BODY.matrix_world.translation.z
    for z in [.14,.55,.86]:
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
            dist=.000001, plane_co=(0,0,z-offset), plane_no=(0,0,1))
    # Bound the ripped openings before deleting faces. Deleting coarse source
    # triangles by centroid alone made long triangular tears instead of the
    # short horizontal openings of the reference.
    for plane_co,plane_no in [((0,0,z-offset),(0,0,1)) for z in [.63,.675]] + [((x,0,0),(1,0,0)) for x in [-.17,-.05,.05,.17]]:
        selected = [f for f in bm.faces if f.material_index==0 and .50<(BODY.matrix_world@f.calc_center_median()).z<.81]
        edges = {e for f in selected for e in f.edges}
        verts = {v for f in selected for v in f.verts}
        bmesh.ops.bisect_plane(bm,geom=list(verts)+list(edges)+selected,dist=.000001,plane_co=plane_co,plane_no=plane_no)
    remove = []
    source_uv = bm.loops.layers.uv.active
    for face in bm.faces:
        p = BODY.matrix_world @ face.calc_center_median()
        avg_uv = sum((loop[source_uv].uv for loop in face.loops),Vector((0,0)))/len(face.loops)
        swatch = pixels[min(1023,max(0,int(avg_uv.y*1024))), min(1023,max(0,int(avg_uv.x*1024)))]
        denim = (avg_uv.y>.54 and (avg_uv.x<.31 or avg_uv.x>.69)) or (swatch[2]>swatch[0]*1.10 and swatch[1]>swatch[0]*1.03)
        if face.material_index==0 and .14001<p.z<.54999:
            remove.append(face)
        elif face.material_index==0 and p.z<.55 and denim:
            remove.append(face)
        elif face.material_index==0 and .86001<p.z<1.08 and abs(p.x)<.26 and denim and not .32<avg_uv.x<.68:
            # The retained source belt/jean waistband otherwise pokes through
            # a slimmer straight shirt after the original belly is reduced.
            remove.append(face)
        elif face.material_index==0 and .63001<p.z<.67499 and p.y>.045 and .05001<abs(p.x)<.16999:
            remove.append(face)
    bmesh.ops.delete(bm, geom=remove, context='FACES')
    bm.to_mesh(BODY.data)
    bm.free()
    BODY.data.update()
    uv = BODY.data.uv_layers.active
    uv.name = 'UVMap'
    layer = colors(BODY)
    shirt_vertices = set()
    for poly in BODY.data.polygons:
        if poly.material_index!=0:
            continue
        center = sum((BODY.matrix_world @ BODY.data.vertices[i].co for i in poly.vertices), Vector())/len(poly.vertices)
        avg = sum((uv.data[i].uv for i in poly.loop_indices), Vector((0,0)))/len(poly.loop_indices)
        sample = pixels[min(1023,max(0,int(avg.y*1024))), min(1023,max(0,int(avg.x*1024)))]
        cloth = center.z>.82 and abs(center.x)<.46 and ((.32<avg.x<.68) or (center.z>1.19 and sample[2]>sample[0]*1.10))
        if cloth:
            shirt_vertices.update(poly.vertices)
            for loop in poly.loop_indices:
                uv.data[loop].uv = PALETTE_UV
                layer.data[loop].color = (.97,.97,.955,1)
        elif center.z>.96 and sample[0]>sample[2]*1.1:
            for loop in poly.loop_indices:
                layer.data[loop].color = (.99,.85,.74,1)
    inverse = BODY.matrix_world.inverted()
    for vertex in BODY.data.vertices:
        p = BODY.matrix_world @ vertex.co
        if vertex.index in shirt_vertices:
            if abs(p.x)<.26:
                source_z=p.z
                p.x *= 1.12
                p.y *= 1.12
                fall=max(0,min(1,(1.17-source_z)/.24))
                p.y *= 1.0-.24*fall
                p.z = max(.84,p.z-.17*fall)
            else:
                sign = -1 if p.x<0 else 1
                shoulder = Vector((sign*.21037,-.02539,1.42811))
                p = shoulder+(p-shoulder)*1.40
        vertex.co = inverse @ p
    fit_photo_face()
    material_indices = [p.material_index for p in BODY.data.polygons]
    BODY.data.materials.clear()
    BODY.data.materials.append(BODY_MATERIAL)
    BODY.data.materials.append(HEAD_MATERIAL)
    for poly,index in zip(BODY.data.polygons,material_indices):
        poly.material_index=index
    BODY['source'] = 'Microsoft Rocketbox Male Adult 16, MIT, Copyright 2020 Microsoft; VRM conversion Shapeweld'
    BODY['identity_note'] = 'User photo-reference face adaptation on the Monarca pilot; not a facial scan'
    log(f'Body cut and shirt shaped; shirt vertices {len(shirt_vertices)}')

def bare_legs():
    for sign, side in [(-1,'Left'),(1,'Right')]:
        rings = [(.78,.067),(.58,.061),(.50,.059),(.36,.062),(.21,.043),(.108,.033)]
        verts = []
        for z,radius in rings:
            x = sign*(.10948+(.497-z)*.0185)
            y = .0163 if z>.3 else .0163-(.3-z)*.16
            for j in range(12):
                angle = math.tau*j/12
                verts.append((x+radius*math.cos(angle),y+radius*.94*math.sin(angle),z))
        faces = []
        for i in range(len(rings)-1):
            for j in range(12):
                faces.append((i*12+j,i*12+(j+1)%12,(i+1)*12+(j+1)%12,(i+1)*12+j))
        faces.extend([tuple(reversed(range(12))),tuple((len(rings)-1)*12+j for j in range(12))])
        def weights(point, side=side):
            z = point[2]
            upper = max(0,min(1,(z-.45)/.10))
            foot = max(0,min(1,(.18-z)/.07))
            return {side+'UpLeg':upper,side+'Leg':(1-upper)*(1-foot),side+'Foot':(1-upper)*foot}
        obj = mesh_object(side+'BareCalf',verts,faces,(.99,.85,.74,1),weights)
        # Reuse a small existing skin region; no synthetic skin image.
        uv = obj.data.uv_layers.active
        for loop in uv.data:
            loop.uv = (.105,.29)
        for j in range(4):
            z = .623+j*.013
            center_x = sign*.11
            tube(side+'DenimFray'+str(j),[(center_x-.047,.077,z),(center_x,.080,z-.004),(center_x+.047,.077,z+.002)],
                .0014,(.74,.69,.58,1),side+'UpLeg',sides=3)

def cap():
    verts=[]
    for z,rx,ry in [(1.753,.099,.108),(1.790,.101,.108),(1.824,.081,.086),(1.850,.043,.049),(1.859,.006,.008)]:
        for j in range(20):
            a=math.tau*j/20
            verts.append((rx*math.cos(a),.013+ry*math.sin(a),z))
    faces=[]
    for i in range(4):
        for j in range(20):faces.append((i*20+j,i*20+(j+1)%20,(i+1)*20+(j+1)%20,(i+1)*20+j))
    faces.append(tuple(80+j for j in range(20)))
    mesh_object('BackwardsBlackCap',verts,faces,(.014,.018,.025,1),{'Head':1})
    outline=[(-.075,-.050),(-.101,-.125),(-.083,-.193),(-.045,-.218),(0,-.225),(.045,-.218),(.083,-.193),(.101,-.125),(.075,-.050)]
    verts=[(x,y,1.752+dz-.035*max(0,-y-.05)) for dz in [0,.007] for x,y in outline]
    n=len(outline)
    faces=[tuple(reversed(range(n))),tuple(n+i for i in range(n))]
    faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
    mesh_object('CapBrimBackward',verts,faces,(.012,.016,.021,1),{'Head':1})
    tube('CapFrontStrap',[(-.045,.117,1.756),(0,.123,1.754),(.045,.117,1.756)],.004,(.02,.025,.032,1),'Head',sides=5)

def jewelry_and_bag():
    gold=(.72,.47,.105,1)
    silver=(.65,.67,.70,1)
    path=[(-.063,.015,1.505),(-.080,.092,1.47),(-.068,.150,1.39),(-.038,.172,1.322),(0,.178,1.29),
          (.038,.172,1.322),(.068,.150,1.39),(.080,.092,1.47),(.063,.015,1.505),(.055,-.050,1.51),(-.055,-.050,1.51)]
    tube('SilverChain',path,.0022,silver,'UpperChest',sides=5,closed=True)
    box('CrossVertical',(0,.181,1.266),(.007,.005,.046),silver,'UpperChest')
    box('CrossHorizontal',(0,.181,1.275),(.027,.005,.007),silver,'UpperChest')
    hand=ARM.matrix_world @ ARM.data.bones['LeftHand'].head_local
    elbow=ARM.matrix_world @ ARM.data.bones['LeftForeArm'].head_local
    axis=(hand-elbow).normalized()
    wrist=hand-axis*.032
    north=(Vector((0,1,0))-axis*axis.dot(Vector((0,1,0)))).normalized()
    east=axis.cross(north).normalized()
    # A closed low-sided band, not a simulated bracelet.
    verts=[]
    for z,r in [(-.018,.034),(.018,.034),(-.018,.028),(.018,.028)]:
        for j in range(16):
            a=math.tau*j/16
            verts.append(wrist+axis*z+r*(north*math.cos(a)+east*math.sin(a)))
    faces=[]
    for j in range(16):
        k=(j+1)%16
        faces.extend([(j,k,16+k,16+j),(32+j,48+j,48+k,32+k),
                      (j,32+j,32+k,k),(16+j,16+k,48+k,48+j)])
    mesh_object('GoldWatchBand',verts,faces,gold,{'LeftForeArm':1})
    basis=Matrix((east,axis,north)).transposed()
    box('GoldWatchCase',wrist+north*.038,(.042,.039,.009),gold,'LeftForeArm',basis)
    box('WatchDarkDial',wrist+north*.0434,(.031,.028,.002),(.06,.048,.025,1),'LeftForeArm',basis)
    right=ARM.matrix_world @ ARM.data.bones['RightHand'].head_local
    bag_center=right+Vector((.005,.010,-.160))
    box('SmallBlackBag',bag_center,(.155,.080,.220),(.014,.019,.028,1),'RightHand')
    tube('BagHandle',[bag_center+Vector((-.050,0,.105)),right+Vector((0,.006,-.008)),bag_center+Vector((.050,0,.105))],
         .004,(.018,.023,.031,1),'RightHand',sides=5)

def finish():
    bpy.ops.object.select_all(action='DESELECT')
    for obj in bpy.data.objects:
        if obj.type=='MESH':obj.select_set(True)
    bpy.context.view_layer.objects.active=BODY
    bpy.ops.object.join()
    # Give all connected pieces consistent outward normals. All accessories
    # retain their bone weights after joining into the two-material skin.
    bm=bmesh.new();bm.from_mesh(BODY.data)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(BODY.data);bm.free()
    BODY.data.update();BODY.data.calc_loop_triangles()
    bpy.context.view_layer.update()
    bones=[{'name':b.name,'head_world':list(ARM.matrix_world@b.head_local),'tail_world':list(ARM.matrix_world@b.tail_local),
            'rest_matrix':[list(r) for r in b.matrix_local], 'parent':b.parent.name if b.parent else None}
           for b in ARM.data.bones]
    pts=[BODY.matrix_world@v.co for v in BODY.data.vertices]
    manifest={'source':str(SOURCE),'source_license':'MIT, Copyright 2020 Microsoft Rocketbox',
        'blend':str(WORK/'monarca_geometry.blend'),'forward_blender':'+Y','up_blender':'+Z',
        'armature_world':[list(r) for r in ARM.matrix_world],'canonical_renames':RENAME,'bones':bones,
        'mesh':BODY.name,'vertices':len(BODY.data.vertices),'triangles':len(BODY.data.loop_triangles),
        'materials':[m.name for m in BODY.data.materials],'morph_targets':len(BODY.data.shape_keys.key_blocks) if BODY.data.shape_keys else 0,
        'textures':[{'material':m.name,'images':[{'name':n.image.name,'path':n.image.filepath,'size':list(n.image.size)}
            for n in m.node_tree.nodes if n.type=='TEX_IMAGE' and n.image], 'backface_culling':m.use_backface_culling}
            for m in BODY.data.materials],
        'minimum':[min(p[i] for p in pts) for i in range(3)],'maximum':[max(p[i] for p in pts) for i in range(3)],
        'notes':['T-shirt cloth remapped to white palette; natural hands and denim UV retained.',
                 'Trouser triangles between ankle and knee removed; separate weighted calves added.',
                 'Regional user-photo face fit: fuller cheeks/jaw, rounder nose, fuller lips; rigid eye islands.',
                 'Accessories use bone vertex weights, not duplicated bone-parent transforms.',
                 'Rest bone matrices preserved; canonical anatomical directions should use child head positions.']}
    (WORK/'monarca_geometry_manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf8')
    # Geometry-only handoff. Cameras/lights and the preview pose below are not
    # saved into the source that receives final native animation clips.
    bpy.ops.wm.save_as_mainfile(filepath=str(WORK/'monarca_geometry.blend'))
    log(f"Saved geometry: {manifest['triangles']} tris, {len(BODY.data.materials)} materials, {len(bones)} bones")

def render_probe():
    from mathutils import Quaternion
    for side,angle in [('Left',-.70),('Right',.70)]:
        bone=ARM.data.bones[side+'Arm'];rest=bone.matrix_local.to_quaternion()
        pose=ARM.pose.bones[side+'Arm'];pose.rotation_mode='QUATERNION'
        pose.rotation_quaternion=rest.inverted()@Quaternion(Vector((0,1,0)),angle)@rest
    bpy.context.view_layer.update()
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.device='CPU';scene.cycles.samples=12
    scene.cycles.use_denoising=True
    scene.render.resolution_x=700;scene.render.resolution_y=900;scene.render.resolution_percentage=100
    scene.world=bpy.data.worlds.new('ProbeWorld');scene.world.use_nodes=True
    scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.23,.25,.28,1)
    scene.world.node_tree.nodes['Background'].inputs[1].default_value=.7
    for i,(location,power,size) in enumerate([((2,3,4),500,4),((-3,1,2.5),300,3)]):
        data=bpy.data.lights.new('ProbeArea'+str(i),'AREA');data.energy=power;data.shape='DISK';data.size=size
        light=bpy.data.objects.new(data.name,data);scene.collection.objects.link(light);light.location=location
        light.rotation_euler=(Vector((0,0,1))-light.location).to_track_quat('-Z','Y').to_euler()
    data=bpy.data.cameras.new('GeometryProbeCamera');camera=bpy.data.objects.new(data.name,data);scene.collection.objects.link(camera)
    camera.location=(2.0,4.6,1.9);camera.rotation_euler=(Vector((0,0,.97))-camera.location).to_track_quat('-Z','Y').to_euler();data.lens=72
    scene.camera=camera
    scene.view_settings.view_transform='AgX'
    scene.render.image_settings.file_format='PNG';scene.render.filepath=str(WORK/'monarca_geometry_probe.png')
    bpy.ops.render.render(write_still=True)
    log('Rendered geometry probe')

def main():
    global ARM, BODY
    (WORK / "monarca_geometry_progress.log").write_text("Begin\n", encoding="utf8")
    (WORK / 'monarca_geometry_error.log').unlink(missing_ok=True)
    (WORK / 'monarca_geometry_done.json').unlink(missing_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(SOURCE))
    inspect_source()
    log("Source inspected")
    ARM=next(o for o in bpy.data.objects if o.type=='ARMATURE')
    BODY=max((o for o in bpy.data.objects if o.type=='MESH'),key=lambda o:len(o.data.vertices))
    for obj in list(bpy.data.objects):
        if obj.type=='MESH' and obj!=BODY:
            bpy.data.objects.remove(obj,do_unlink=True)
    pixels=prepare_materials()
    canonical_rig()
    body_geometry(pixels)
    bare_legs();cap();jewelry_and_bag()
    finish()
    render_probe()
    (WORK/'monarca_geometry_done.json').write_text(json.dumps({'complete':True,'blend':str(WORK/'monarca_geometry.blend')}),encoding='utf8')

try:
    main()
except Exception:
    (WORK / "monarca_geometry_error.log").write_text(traceback.format_exc(), encoding="utf8")
    raise
