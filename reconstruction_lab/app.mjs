import {fitHomography,projectPoint,createFacadeMesh,completeColumn,mergeMeshes} from './geometry.mjs';

const $=id=>document.getElementById(id);
const asPoint=p=>({x:p[0],y:p[1]});
const COLORS=['#ffbd69','#71ddc3','#8cbdff','#f0a4dd'];
const LABELS=['II','ID','SD','SI'];
const sample={
 A:'302653008018945',B:'816169235980892',
 cornersA:[[454,1003],[526,1058],[592,836],[541,761]],
 cornersB:[[176,808],[327,925],[439,634],[344,491]],
 checks:[{source:{x:533,y:834},target:{x:330,y:599},origin:'manual_example'},{source:{x:512,y:923},target:{x:285,y:712},origin:'manual_example'}]
};
const state={refs:[],mode:'corners',photos:{A:{},B:{}},checks:[],pending:null,history:[],model:null,metadata:null};
const clone=x=>JSON.parse(JSON.stringify(x));
function saveUndo(){state.history.push(clone({A:state.photos.A.points,B:state.photos.B.points,checks:state.checks}));if(state.history.length>40)state.history.shift();}
function message(text){$('error').textContent=text;$('error').hidden=!text;}
function number(id,min,max){const v=Number($(id).value);if(!Number.isFinite(v)||v<min||v>max)throw new Error(`Revisa ${$(id).parentElement.textContent.trim()}: debe estar entre ${min} y ${max}.`);return v;}
function validQuad(points){
 if(!points||points.length!==4)return false;
 let sign=0,area=0;
 for(let i=0;i<4;i++){const a=points[i],b=points[(i+1)%4],c=points[(i+2)%4];const cross=(b.x-a.x)*(c.y-b.y)-(b.y-a.y)*(c.x-b.x);if(Math.abs(cross)<1e-5)return false;if(sign&&Math.sign(cross)!==sign)return false;sign=Math.sign(cross);area+=a.x*b.y-b.x*a.y;}
 return Math.abs(area)>20;
}
async function loadPhoto(key,id){
 const ref=state.refs.find(r=>r.id===id);if(!ref)throw new Error('No se encontró la referencia.');
 const response=await fetch(ref.localUrl||`/references/${ref.local_file}`);if(!response.ok)throw new Error('No se pudo abrir la fotografía.');
 const blob=await response.blob();const data=await new Promise((resolve,reject)=>{const r=new FileReader();r.onload=()=>resolve(r.result);r.onerror=reject;r.readAsDataURL(blob);});
 const img=new Image();await new Promise((resolve,reject)=>{img.onload=resolve;img.onerror=reject;img.src=data;});
 state.photos[key]={ref,img,data,points:[{x:img.width*.2,y:img.height*.85},{x:img.width*.8,y:img.height*.85},{x:img.width*.8,y:img.height*.25},{x:img.width*.2,y:img.height*.25}],next:0};
 $('photo'+key).value=id;
}
function fitCanvas(canvas){const dpr=window.devicePixelRatio||1;const w=canvas.clientWidth,h=canvas.clientHeight;const cw=Math.round(w*dpr),ch=Math.round(h*dpr);if(canvas.width!==cw||canvas.height!==ch){canvas.width=cw;canvas.height=ch;}return {w,h,dpr};}
function drawPhoto(key){
 const photo=state.photos[key],canvas=$('canvas'+key),{w,h,dpr}=fitCanvas(canvas),ctx=canvas.getContext('2d');ctx.setTransform(dpr,0,0,dpr,0,0);ctx.clearRect(0,0,w,h);if(!photo.img)return;
 const scale=Math.min(w/photo.img.width,h/photo.img.height),iw=photo.img.width*scale,ih=photo.img.height*scale,x=(w-iw)/2,y=(h-ih)/2;photo.rect={x,y,scale};ctx.drawImage(photo.img,x,y,iw,ih);
 const screen=p=>({x:x+p.x*scale,y:y+p.y*scale});
 if(photo.points?.length){ctx.beginPath();photo.points.forEach((p,i)=>{const q=screen(p);if(i===0)ctx.moveTo(q.x,q.y);else ctx.lineTo(q.x,q.y);});ctx.closePath();ctx.fillStyle='#65e0bb20';ctx.fill();ctx.strokeStyle='#72e7c7';ctx.lineWidth=2;ctx.stroke();
 photo.points.forEach((p,i)=>{const q=screen(p);ctx.beginPath();ctx.arc(q.x,q.y,6,0,Math.PI*2);ctx.fillStyle=COLORS[i];ctx.fill();ctx.strokeStyle='#10222e';ctx.lineWidth=2;ctx.stroke();ctx.font='bold 12px Segoe UI';ctx.fillStyle='#fff';ctx.strokeStyle='#071018';ctx.lineWidth=4;ctx.strokeText(LABELS[i],q.x+9,q.y-7);ctx.fillText(LABELS[i],q.x+9,q.y-7);});}
 state.checks.forEach((pair,i)=>{const p=key==='A'?pair.source:pair.target,q=screen(p);ctx.fillStyle='#fff';ctx.strokeStyle='#07221a';ctx.lineWidth=3;ctx.beginPath();ctx.arc(q.x,q.y,4,0,Math.PI*2);ctx.stroke();ctx.fill();ctx.font='bold 12px Segoe UI';ctx.strokeText('V'+(i+1),q.x+6,q.y+15);ctx.fillText('V'+(i+1),q.x+6,q.y+15);
  if(key==='B'&&state.alignment){const pred=screen(projectPoint(state.alignment.matrix,pair.source));ctx.strokeStyle='#ffb45b';ctx.lineWidth=1.5;ctx.beginPath();ctx.moveTo(q.x,q.y);ctx.lineTo(pred.x,pred.y);ctx.moveTo(pred.x-4,pred.y-4);ctx.lineTo(pred.x+4,pred.y+4);ctx.moveTo(pred.x+4,pred.y-4);ctx.lineTo(pred.x-4,pred.y+4);ctx.stroke();}});
 if(key==='A'&&state.pending){const q=screen(state.pending);ctx.strokeStyle='#ffd391';ctx.beginPath();ctx.arc(q.x,q.y,9,0,Math.PI*2);ctx.stroke();}
 $('hint'+key).textContent=`${photo.img.width} × ${photo.img.height} · ${photo.ref.id} · Esquina siguiente: ${LABELS[photo.next||0]}`;
}
function pixelAt(key,e){const photo=state.photos[key],bounds=$('canvas'+key).getBoundingClientRect();if(!photo.rect)return null;const x=(e.clientX-bounds.left-photo.rect.x)/photo.rect.scale,y=(e.clientY-bounds.top-photo.rect.y)/photo.rect.scale;if(x<0||y<0||x>photo.img.width||y>photo.img.height)return null;return {x,y};}
function installPhotoInput(key){
 const canvas=$('canvas'+key);let drag=null;
 canvas.addEventListener('pointerdown',e=>{const p=pixelAt(key,e);if(!p)return;message('');
 if(state.mode==='checks'){if(key==='A'){state.pending=p;$('markHint').textContent='Ahora marca ese mismo detalle en la foto B.';}else if(state.pending){saveUndo();state.checks.push({source:state.pending,target:p,origin:'manual_user'});state.pending=null;rebuild();$('markHint').textContent='Comprobación añadida. Puedes marcar otro punto en A y luego en B.';}else $('markHint').textContent='Empieza marcando un detalle en la foto A.';drawPhoto('A');drawPhoto('B');return;}
 const photo=state.photos[key];let index=photo.points.findIndex(q=>Math.hypot(q.x-p.x,q.y-p.y)*photo.rect.scale<13);if(index<0)index=photo.next||0;saveUndo();drag=index;photo.points[index]=p;photo.next=(index+1)%4;canvas.setPointerCapture(e.pointerId);rebuild();});
 canvas.addEventListener('pointermove',e=>{if(drag===null)return;const p=pixelAt(key,e);if(!p)return;state.photos[key].points[drag]=p;queueRebuild();});
 canvas.addEventListener('pointerup',()=>{drag=null;});canvas.addEventListener('pointercancel',()=>{drag=null;});
}
let queued=false;function queueRebuild(){if(queued)return;queued=true;requestAnimationFrame(()=>{queued=false;rebuild();});}
function setMode(mode){state.mode=mode;state.pending=null;$('cornerMode').className=mode==='corners'?'selected':'secondary';$('checkMode').className=mode==='checks'?'selected':'secondary';$('markHint').textContent=mode==='checks'?'Marca un detalle en A y el mismo detalle en B. Estos puntos no se usan para ajustar las esquinas.':'Arrastra las esquinas o pulsa para colocar la siguiente. Orden: II, ID, SD, SI.';drawPhoto('A');drawPhoto('B');}

function rebuild(){
 try{
  message('');const A=state.photos.A,B=state.photos.B;if(!A.img||!B.img)return;if(!validQuad(A.points)||!validQuad(B.points))throw new Error('Las cuatro esquinas deben rodear un plano sin cruzarse. Revisa el orden II, ID, SD, SI.');
  const width=number('width',.5,100),height=number('height',.5,60),depth=number('depth',.05,30);
  const source=[{x:0,y:0},{x:width,y:0},{x:width,y:height},{x:0,y:height}];
  const plane=fitHomography(source.map((p,i)=>({source:p,target:A.points[i]})));
  const alignment=fitHomography(A.points.map((p,i)=>({source:p,target:B.points[i]})),{validationPairs:state.checks});state.alignment=alignment;
  const facade=createFacadeMesh({width,height,depth,homography:plane.matrix,imageWidth:A.img.width,imageHeight:A.img.height,segmentsX:32,segmentsY:32});
  let mesh=facade,column=null;
  $('columnFields').hidden=!$('column').checked;
  if($('column').checked){const radius=number('radius',.03,1),observedBottom=number('observedBottom',0,height),observedTop=number('observedTop',0,height);column=completeColumn({radius,observedBottom,observedTop,baseY:0,topY:height,centerX:width*.78,centerZ:radius*2,segments:24});mesh=mergeMeshes([facade,column.mesh]);$('columnStatus').textContent=`Suelo 0 m · techo ${height.toFixed(2)} m. Sección circular y límites indicados manualmente.`;}
  state.model=mesh;state.metadata={schema:1,method:'own_manual_planar_projection',camera_pose_solved:false,depth_measured:false,units:'metres_assumed_from_user',dimensions:{width,height,depth},dimension_source:'user_entered_assumptions',corners:{A:A.points,B:B.points},photographs:{A:A.ref,B:B.ref},homography_A_to_B:alignment.matrix,fit:alignment.fit,independent_validation:alignment.validation,validation_points:state.checks,completion:column?.metadata||null,limitations:['Planar facade only; no free camera pose recovery.','Lens distortion is not estimated.','Dimensions and depth are user assumptions.','Column observations are manual; completion is a geometric hypothesis.','Photograph can contain occluders and lighting baked into its appearance.']};
  renderer.setMesh(mesh,{width,height,depth});renderer.setImage(A.img);
  const errors=state.checks.map(p=>{const q=projectPoint(alignment.matrix,p.source);return Math.hypot(q.x-p.target.x,q.y-p.target.y);});
  const box=$('alignment');if(!errors.length){box.className='notice warn';box.textContent='Falta una comprobación independiente. El ajuste de las cuatro esquinas no demuestra que las fotos estén alineadas correctamente.';}else{const rms=Math.sqrt(errors.reduce((s,x)=>s+x*x,0)/errors.length);box.className=rms<=5?'notice good':'notice warn';box.textContent=`${errors.length} comprobaciones independientes · error RMS ${rms.toFixed(2)} px en la foto B. ${rms<=5?'Coincidencia local consistente con estas marcas; no demuestra profundidad real.':'Revisa las marcas, el plano elegido y la distorsión de lente.'}`;}
  $('checks').replaceChildren(...errors.map((error,i)=>{const span=document.createElement('span');span.className='check-item';span.textContent=`V${i+1}: ${error.toFixed(2)} px · ${state.checks[i].origin==='manual_example'?'ejemplo manual':'marca tuya'}`;return span;}));
  $('geometryStatus').textContent=`${(mesh.indices.length/3).toLocaleString('es')} triángulos · Frente fotográfico y laterales cerrados · Medidas introducidas, no recuperadas.`;
  $('export').disabled=false;
 }catch(error){state.model=null;$('export').disabled=true;message(error.message);}
 drawPhoto('A');drawPhoto('B');
}

// Native WebGL viewer: original shader/matrix/orbit implementation, no 3D engine.
const vsub=(a,b)=>a.map((x,i)=>x-b[i]);const dot=(a,b)=>a.reduce((s,x,i)=>s+x*b[i],0);const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];const norm=a=>{const d=Math.hypot(...a);return a.map(x=>x/d);};
function multiply(a,b){const out=new Float32Array(16);for(let c=0;c<4;c++)for(let r=0;r<4;r++)for(let k=0;k<4;k++)out[c*4+r]+=a[k*4+r]*b[c*4+k];return out;}
function perspective(fov,aspect,near,far){const f=1/Math.tan(fov/2),d=1/(near-far);return new Float32Array([f/aspect,0,0,0,0,f,0,0,0,0,(far+near)*d,-1,0,0,2*far*near*d,0]);}
function lookAt(eye,target){const z=norm(vsub(eye,target)),x=norm(cross([0,1,0],z)),y=cross(z,x);return new Float32Array([x[0],y[0],z[0],0,x[1],y[1],z[1],0,x[2],y[2],z[2],0,-dot(x,eye),-dot(y,eye),-dot(z,eye),1]);}
class Viewer{
 constructor(canvas){this.canvas=canvas;this.gl=canvas.getContext('webgl',{antialias:true,preserveDrawingBuffer:true});if(!this.gl)throw new Error('No se pudo iniciar WebGL.');const gl=this.gl;const shader=(kind,source)=>{const s=gl.createShader(kind);gl.shaderSource(s,source);gl.compileShader(s);if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(s));return s;};
 this.program=gl.createProgram();gl.attachShader(this.program,shader(gl.VERTEX_SHADER,'attribute vec3 aPosition; attribute vec3 aNormal; attribute vec2 aUV; uniform mat4 uMatrix; varying vec3 vNormal; varying vec2 vUV; void main(){gl_Position=uMatrix*vec4(aPosition,1.0);vNormal=aNormal;vUV=aUV;}'));
 gl.attachShader(this.program,shader(gl.FRAGMENT_SHADER,'precision mediump float; varying vec3 vNormal; varying vec2 vUV; uniform sampler2D uPhoto; uniform int uMaterial; void main(){if(uMaterial==0){gl_FragColor=vec4(texture2D(uPhoto,vUV).rgb,1.0);}else{vec3 c=uMaterial==2?vec3(0.94,0.57,0.17):vec3(0.46,0.56,0.65);float light=0.58+0.42*max(dot(normalize(vNormal),normalize(vec3(-0.4,0.8,0.6))),0.0);gl_FragColor=vec4(c*light,1.0);}}'));
 gl.linkProgram(this.program);if(!gl.getProgramParameter(this.program,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(this.program));this.locations={position:gl.getAttribLocation(this.program,'aPosition'),normal:gl.getAttribLocation(this.program,'aNormal'),uv:gl.getAttribLocation(this.program,'aUV'),matrix:gl.getUniformLocation(this.program,'uMatrix'),material:gl.getUniformLocation(this.program,'uMaterial'),photo:gl.getUniformLocation(this.program,'uPhoto')};
 this.texture=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,this.texture);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,1,1,0,gl.RGBA,gl.UNSIGNED_BYTE,new Uint8Array([120,160,170,255]));gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
 this.buffers={};this.yaw=.38;this.pitch=.12;this.zoom=1;this.dimensions={width:3,height:7,depth:1.2};let drag=null;
 canvas.addEventListener('pointerdown',e=>{drag={x:e.clientX,y:e.clientY};canvas.setPointerCapture(e.pointerId);});canvas.addEventListener('pointermove',e=>{if(!drag)return;this.yaw+=(e.clientX-drag.x)*.009;this.pitch=Math.max(-1.3,Math.min(1.3,this.pitch+(e.clientY-drag.y)*.009));drag={x:e.clientX,y:e.clientY};this.draw();});canvas.addEventListener('pointerup',()=>drag=null);canvas.addEventListener('pointercancel',()=>drag=null);canvas.addEventListener('wheel',e=>{e.preventDefault();this.zoom=Math.max(.32,Math.min(4,this.zoom*Math.exp(e.deltaY*.001)));this.draw();},{passive:false});canvas.addEventListener('dblclick',()=>this.reset());
 }
 reset(){this.yaw=.38;this.pitch=.12;this.zoom=1;this.draw();}
 setImage(image){if(this.image===image)return;this.image=image;const gl=this.gl;gl.bindTexture(gl.TEXTURE_2D,this.texture);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,false);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);this.draw();}
 setMesh(mesh,dimensions){this.mesh=mesh;this.dimensions=dimensions;const gl=this.gl;for(const b of Object.values(this.buffers))gl.deleteBuffer(b);this.buffers={};for(const [key,source]of [['position',mesh.positions],['normal',mesh.normals],['uv',mesh.uvs]]){const buffer=gl.createBuffer();this.buffers[key]=buffer;gl.bindBuffer(gl.ARRAY_BUFFER,buffer);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(source),gl.STATIC_DRAW);}if(mesh.positions.length/3>65535)throw new Error('La prueba admite hasta 65.535 vértices.');this.buffers.index=gl.createBuffer();gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,this.buffers.index);gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,new Uint16Array(mesh.indices),gl.STATIC_DRAW);this.draw();}
 draw(){const gl=this.gl;fitCanvas(this.canvas);gl.viewport(0,0,this.canvas.width,this.canvas.height);gl.clearColor(.045,.071,.10,1);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);if(!this.mesh)return;gl.enable(gl.DEPTH_TEST);gl.enable(gl.CULL_FACE);gl.cullFace(gl.BACK);gl.useProgram(this.program);const {width,height,depth}=this.dimensions,target=[width*.5,height*.5,-depth*.5],distance=Math.hypot(width,height,depth)*1.6*this.zoom;const eye=[target[0]+Math.sin(this.yaw)*Math.cos(this.pitch)*distance,target[1]+Math.sin(this.pitch)*distance,target[2]+Math.cos(this.yaw)*Math.cos(this.pitch)*distance];const matrix=multiply(perspective(Math.PI/4,this.canvas.width/this.canvas.height,.01,10000),lookAt(eye,target));gl.uniformMatrix4fv(this.locations.matrix,false,matrix);gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,this.texture);gl.uniform1i(this.locations.photo,0);for(const [key,size]of [['position',3],['normal',3],['uv',2]]){gl.bindBuffer(gl.ARRAY_BUFFER,this.buffers[key]);gl.enableVertexAttribArray(this.locations[key]);gl.vertexAttribPointer(this.locations[key],size,gl.FLOAT,false,0,0);}gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,this.buffers.index);for(const group of this.mesh.groups){gl.uniform1i(this.locations.material,group.material);gl.drawElements(gl.TRIANGLES,group.count,gl.UNSIGNED_SHORT,group.start*2);}}
}
let renderer;
async function restoreSample(){
 $('sample').disabled=true;try{await Promise.all([loadPhoto('A',sample.A),loadPhoto('B',sample.B)]);state.photos.A.points=sample.cornersA.map(asPoint);state.photos.B.points=sample.cornersB.map(asPoint);state.checks=clone(sample.checks);state.history=[];state.pending=null;$('width').value=3;$('height').value=7;$('depth').value=1.2;$('column').checked=false;setMode('corners');rebuild();renderer.reset();}catch(error){message(error.message);}finally{$('sample').disabled=false;}}
async function exportModel(){if(!state.model)return;$('export').disabled=true;try{const result=await fetch('/api/export',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({name:'fachada_motor_propio',mesh:{positions:Array.from(state.model.positions),normals:Array.from(state.model.normals),uvs:Array.from(state.model.uvs),indices:Array.from(state.model.indices),groups:state.model.groups},imageDataUrl:state.photos.A.data,metadata:state.metadata})});const data=await result.json();if(!result.ok)throw new Error(data.error||'No se pudo guardar el modelo.');const container=$('exportResult');container.replaceChildren();const p=document.createElement('p');p.textContent=`Guardado: ${(data.bytes/1024).toFixed(0)} KB. El informe conserva marcas, hipótesis y comprobaciones.`;container.append(p);for(const [text,url]of [['Abrir GLB',data.glbUrl],['Ver informe',data.metadataUrl]]){const a=document.createElement('a');a.textContent=text;a.href=url;a.target='_blank';a.rel='noopener';container.append(a,document.createElement('br'));}}catch(error){message(error.message);}finally{$('export').disabled=!state.model;}}
async function init(){try{renderer=new Viewer($('viewer'));const response=await fetch('/api/references');if(!response.ok)throw new Error('No se pudieron cargar las referencias locales.');const manifest=await response.json();state.refs=manifest.references;for(const key of ['A','B']){const select=$('photo'+key);state.refs.forEach(ref=>{const option=document.createElement('option');option.value=ref.id;option.textContent=`${ref.id} · ${ref.local_file}`;select.append(option);});select.addEventListener('change',async()=>{try{await loadPhoto(key,select.value);state.checks=[];state.pending=null;rebuild();}catch(error){message(error.message);}});installPhotoInput(key);}
 $('attribution').textContent='Referencias: Mapillary · havana · 24-09-2016 · CC BY-SA 4.0. Las fotografías guardadas se conservan intactas.';
 $('sample').addEventListener('click',restoreSample);$('cornerMode').addEventListener('click',()=>setMode('corners'));$('checkMode').addEventListener('click',()=>setMode('checks'));$('undo').addEventListener('click',()=>{const previous=state.history.pop();if(!previous)return;state.photos.A.points=previous.A;state.photos.B.points=previous.B;state.checks=previous.checks;state.pending=null;rebuild();});$('clearChecks').addEventListener('click',()=>{saveUndo();state.checks=[];state.pending=null;rebuild();});$('build').addEventListener('click',rebuild);$('column').addEventListener('change',rebuild);for(const id of ['width','height','depth','radius','observedBottom','observedTop'])$(id).addEventListener('change',rebuild);$('resetCamera').addEventListener('click',()=>renderer.reset());$('export').addEventListener('click',exportModel);window.addEventListener('resize',()=>{drawPhoto('A');drawPhoto('B');renderer.draw();});await restoreSample();
 }catch(error){message(error.message);$('alignment').textContent='No se pudo iniciar la prueba.';}}
init();
