"""Editable architectural study, separate from the MyCity generator and map.
Dimensions are approximate design values, not measurements of the depth mesh.
Run with Blender --background --threads 4 --python this_file.
"""
import bpy, bmesh, json, math, hashlib
from pathlib import Path
from mathutils import Vector

OUT = Path(r'C:\mycity\assets\architecture\monte_matadero_solid')
SOURCE = Path(r'C:\Users\valdy\Downloads\glbscene_All_camFalse_meshTrue_blackTrue_whiteFalse.glb')
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1
groups = {}
cube_meshes = {}
def material(name, color):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color,1)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (*color,1)
    bsdf.inputs['Roughness'].default_value = .87
    return m
cream=material('Cal clara',(.69,.66,.57))
trim=material('Molduras marfil',(.82,.79,.69))
blue=material('Azul fachada y columnas',(.18,.40,.49))
wood=material('Carpinteria madera',(.19,.15,.11))
dark=material('Sombra del vano',(.055,.066,.064))
iron=material('Hierro oscuro',(.065,.075,.073))
roof=material('Cubierta gris',(.43,.44,.41))
street=material('Asfalto',(.23,.25,.25))
paving=material('Acera y portales',(.62,.59,.50))
def register(o,name,mat,group):
    o.name=name
    o.data.materials.append(mat)
    groups.setdefault(group,[]).append(o)
    return o
def box(name, p, size, mat, group):
    if mat.name not in cube_meshes:
        mesh=bpy.data.meshes.new('Cubo cerrado '+mat.name)
        mesh.from_pydata([(-.5,-.5,-.5),(.5,-.5,-.5),(.5,.5,-.5),(-.5,.5,-.5),(-.5,-.5,.5),(.5,-.5,.5),(.5,.5,.5),(-.5,.5,.5)],[],[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)])
        mesh.materials.append(mat)
        mesh.update()
        cube_meshes[mat.name]=mesh
    o=bpy.data.objects.new(name,cube_meshes[mat.name])
    scene.collection.objects.link(o)
    o.location=p
    o.scale=size
    groups.setdefault(group,[]).append(o)
    return o
def column(x,y,h,mat,group,round=False):
    box('Basamento cerrado',(x,y,.24),(.58,.58,.48),trim,group)
    if round:
        bpy.ops.mesh.primitive_cylinder_add(vertices=16,radius=.22,depth=h-.68,location=(x,y,(h+.12)*.5))
        register(bpy.context.object,'Fuste redondo con tapas',mat,group)
    else:
        box('Fuste cuadrado',(x,y,h*.5),(.42,.42,h),mat,group)
    box('Capitel',(x,y,h-.16),(.64,.64,.32),trim,group)
def railing(x,y,width,z,sign,group):
    for h in [.15,1.03]:
        box('Pasamanos',(x,y,z+h),(.045,width,.045),iron,group)
    count=math.ceil(width/.19)
    for j in range(count+1):
        box('Barrote',(x,y-width*.5+j*width/count,z+.58),(.026,.026,.86),iron,group)
    for end in [-1,1]:
        box('Retorno pasamanos',(x-sign*.51,y+end*width*.5,z+1.03),(1.02,.045,.045),iron,group)
def bay(face,sign,y,width,z,height,mat,group,door=False):
    ow=1.5 if not door else 1.65
    sill=.64 if not door else .12
    oh=min(2.55,height-sill-.48) if not door else 3.15
    depth=.26
    inside=face-sign*depth*.5
    for side in [-1,1]:
        box('Jamba estructural',(inside,y+side*(width+ow)*.25,z+height*.5),(depth,(width-ow)*.5,height),mat,group)
    if sill>.01:
        box('Antepecho de muro',(inside,y,z+sill*.5),(depth,ow,sill),mat,group)
    box('Dintel estructural',(inside,y,z+sill+oh+(height-sill-oh)*.5),(depth,ow,height-sill-oh),mat,group)
    box('Fondo cerrado del vano',(face-sign*.22,y,z+sill+oh*.5),(.08,ow,oh),dark,group)
    box('Hojas de carpinteria',(face-sign*.10,y,z+sill+oh*.5),(.08,ow-.16,oh-.12),wood,group)
    for side in [-1,1]:
        box('Marco vertical',(face+sign*.04,y+side*(ow*.5+.055),z+sill+oh*.5),(.12,.11,oh+.20),trim,group)
    for h in [sill-.045,sill+oh+.045]:
        box('Marco horizontal',(face+sign*.04,y,z+h),(.12,ow+.22,.10),trim,group)
    box('Parteluz',(face+sign*.005,y,z+sill+oh*.5),(.06,.05,oh-.12),trim,group)
    for j in range(1,8):
        box('Liston de madera',(face+sign*.006,y,z+sill+j*oh/8),(.055,ow-.20,.035),wood,group)
def building(name,sign,length,upper_levels,ground_h,level_h,bodymat,colormat,continuous):
    group=name
    front=sign*8.10
    rear=sign*18.10
    ground_front=sign*9.50
    col_x=sign*7.20
    edge=sign*6.90
    h=ground_h+upper_levels*level_h
    # Each slab and wall panel is a closed volume, including unseen backs.
    box('Suelo interior',((rear+ground_front)*.5,length*.5,.10),(abs(rear-ground_front),length-.56,.20),paving,group)
    box('Piso portal',((ground_front+edge)*.5,length*.5,.08),(abs(ground_front-edge),length,.16),paving,group)
    box('Muro posterior',(rear,length*.5,h*.5),(.28,length,h),bodymat,group)
    for y in [.14,length-.14]:
        box('Testero planta baja',((rear+ground_front)*.5,y,ground_h*.5),(abs(rear-ground_front),.28,ground_h),bodymat,group)
        box('Testero superior',((rear+front)*.5,y,ground_h+(h-ground_h)*.5),(abs(rear-front),.28,h-ground_h),bodymat,group)
    bays=7 if sign<0 else 6
    step=length/bays
    for i in range(bays):
        bay(ground_front,-sign,(i+.5)*step,step,.16,ground_h-.16,cream,group,True)
    for i in range(bays+1):
        column(col_x,.35+(length-.7)*i/bays,ground_h,colormat,group,sign>0)
    for k in range(upper_levels):
        z=ground_h+k*level_h
        box('Forjado interior cerrado',((rear+front)*.5,length*.5,z),(abs(rear-front),length-.56,.18),trim,group)
        for i in range(bays):
            y=(i+.5)*step
            bay(front,-sign,y,step,z+.09,level_h-.09,cream,group)
        if continuous:
            slabx=(front+edge)*.5
            box('Losa balcon continuo',(slabx,length*.5,z),(abs(front-edge)+.08,length+.10,.18),trim,group)
            railing(edge+sign*.10,length*.5,length-.40,z+.09,-sign,group)
        else:
            for i in range(bays):
                y=(i+.5)*step
                slab_edge=front-sign*1.10
                box('Losa balcon individual',((front+slab_edge)*.5,y,z),(1.18,2.10,.18),trim,group)
                railing(slab_edge+sign*.06,y,2.0,z+.09,-sign,group)
    # A continuous porch ceiling supported by columns, joined to the body.
    box('Techo cerrado del portal',((rear+edge)*.5,length*.5,ground_h-.10),(abs(rear-edge),length+.10,.20),trim,group)
    box('Cubierta cerrada',((rear+front)*.5,length*.5,h),(abs(rear-front)+.10,length+.10,.22),roof,group)
    for x in [rear,front]:
        box('Pretil longitudinal',(x,length*.5,h+.36),(.20,length,.60),bodymat,group)
    for y in [0,length]:
        box('Pretil testero',((rear+front)*.5,y,h+.36),(abs(rear-front),.20,.60),bodymat,group)
    for y in [length*.27,length*.73]:
        box('Ventilacion de cubierta',((rear+front)*.5,y,h+.46),(.52,.52,.70),trim,group)
    for z in [ground_h-.20,h-.22]:
        box('Cornisa proporcionada',(front-sign*.09,length*.5,z),(.46,length+.10,.20),trim,group)
    return dict(name=name,length_m=length,height_m=h,portal_depth_m=abs(ground_front-edge),upper_levels=upper_levels)

design=[building('Edificio_Azul',-1,27.30,2,4.20,3.50,blue,blue,True),building('Edificio_Claro',1,23.40,1,4.20,4.00,cream,cream,False)]
box('Calzada 12.8m',(0,14,-.14),(12.80,34,.22),street,'Calle_Aceras')
for sign in [-1,1]:
    box('Acera',(sign*6.65,14,-.015),(.50,34,.19),paving,'Calle_Aceras')

# Keep source in its own hidden collection at the original transform. It is
# an unregistered depth reference, not a measured survey of the new design.
bpy.ops.import_scene.gltf(filepath=str(SOURCE))
refs=[o for o in bpy.context.selected_objects if o.type=='MESH']
reference=bpy.data.collections.new('REFERENCIA_ORIGINAL_OCULTA_NO_ALINEADA')
scene.collection.children.link(reference)
for o in refs:
    for coll in list(o.users_collection): coll.objects.unlink(o)
    reference.objects.link(o)
reference.hide_viewport=True
reference.hide_render=True

base=bpy.data.collections.new('CONSTRUCCION_SOLIDA_EDITABLE')
scene.collection.children.link(base)
for name,objects in groups.items():
    coll=bpy.data.collections.new(name)
    base.children.link(coll)
    for o in objects:
        if o.data.users>1: o.data=o.data.copy()
        for old in list(o.users_collection): old.objects.unlink(o)
        coll.objects.link(o)

scene.render.engine='BLENDER_WORKBENCH'
scene.display.shading.light='STUDIO'
scene.display.shading.color_type='MATERIAL'
scene.display.shading.show_shadows=True
scene.display.shading.show_cavity=True
scene.display.shading.cavity_type='BOTH'
scene.display.shading.background_type='WORLD'
scene.world=bpy.data.worlds.new('Estudio')
scene.world.color=(.12,.14,.16)
scene.render.resolution_x=1200
scene.render.resolution_y=900
scene.render.resolution_percentage=100
camdata=bpy.data.cameras.new('Revision')
camera=bpy.data.objects.new('Revision',camdata)
scene.collection.objects.link(camera)
scene.camera=camera
target=Vector((0,12,4.0))
camera.location=(37,-43,34)
camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler()
camdata.type='ORTHO'
camdata.ortho_scale=49
camdata.clip_end=500
scene.render.filepath=str(OUT/'vista_construccion.png')
bpy.ops.render.render(write_still=True)
camera.location=(0,-17,2.1)
camera.rotation_euler=(Vector((0,18,4))-camera.location).to_track_quat('-Z','Y').to_euler()
camdata.type='PERSP'
camdata.lens=30
scene.render.filepath=str(OUT/'vista_calle.png')
bpy.ops.render.render(write_still=True)
camera.location=(37,-43,34)
camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler()
camdata.type='ORTHO'
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_distance=60
        area.spaces.active.region_3d.view_location=target
        area.spaces.active.region_3d.view_rotation=camera.rotation_euler.to_quaternion()
        area.spaces.active.shading.color_type='MATERIAL'
scene['NOTA']='Estudio arquitectonico aproximado. Referencia GLB original oculta, sin registro metrico. No integrado en MyCity.'
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'monte_matadero_construccion_solida.blend'))

# Export only the architectural study, grouped into three static meshes.
validation=[]
joined=[]
for name,objects in groups.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects: o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    # Joining into a shared unit cube would otherwise modify every object
    # using that mesh, including the other building and the road.
    objects[0].data=objects[0].data.copy()
    bpy.ops.object.join()
    o=bpy.context.object
    o.name=name
    bm=bmesh.new(); bm.from_mesh(o.data)
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    boundary=sum(e.is_boundary for e in bm.edges)
    nonmanifold=sum(not e.is_manifold for e in bm.edges)
    bm.to_mesh(o.data); bm.free()
    o.data.calc_loop_triangles()
    validation.append(dict(name=name,triangles=len(o.data.loop_triangles),boundary_edges=boundary,nonmanifold_edges=nonmanifold))
    assert boundary==0 and nonmanifold==0,(name,boundary,nonmanifold)
    joined.append(o)
bpy.ops.object.select_all(action='DESELECT')
for o in joined: o.select_set(True)
bpy.context.view_layer.objects.active=joined[0]
bpy.ops.export_scene.gltf(filepath=str(OUT/'monte_matadero_construccion_solida.glb'),export_format='GLB',use_selection=True,export_cameras=False,export_lights=False)
(OUT/'validacion.json').write_text(json.dumps(dict(source=str(SOURCE),source_sha256=hashlib.sha256(SOURCE.read_bytes()).hexdigest(),scope='approximate_architectural_study_not_registered_to_map',design=design,meshes=validation,source_reference_hidden_in_blend=True),indent=2),encoding='utf-8')
(OUT/'terminado.txt').write_text('Base solida y editable exportada. No es reconstruccion metrica ni fotogrametria reparada.')
