// Convert the corrected Irigo web masters to articulated Godot rolling stock.
// Positions are metres. Blender's authored A cab points along +X in the web files.
import fs from 'node:fs/promises';
import path from 'node:path';
import { Document, NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { copyToDocument, prune } from '@gltf-transform/functions';
import { MeshoptDecoder, MeshoptSimplifier } from 'meshoptimizer';
import crypto from 'node:crypto';

const [sourceDir, anchorsPath, outputDir] = process.argv.slice(2);
if (!outputDir) throw new Error('Usage: node build.mjs <source GLBs> <Blender anchors.json> <output folder>');
await Promise.all([MeshoptDecoder.ready, MeshoptSimplifier.ready]);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({'meshopt.decoder': MeshoptDecoder});
const references = JSON.parse(await fs.readFile(anchorsPath, 'utf8'));
// Centres of bellows and pairs of leaves, measured in the Blender masters.
const specs = {
  '302': {id:'angers__citadis_302', half:16.2, width:2.4, joints:[-9.895,-2.445,2.445,9.895], doors:[-13.55,-8.475,-3.84,3.84,8.475,13.55]},
  '305': {id:'angers__citadis_x05', half:16.5, width:2.4, joints:[-10.125,-2.425,2.425,10.125], doors:[-13.43,-8.75,-3.78,3.78,8.75,13.43]},
  '405': {id:'angers__concept_citadis_405', half:22, width:2.65, joints:[-15.625,-7.925,-3.275,3.275,7.925,15.625], doors:[-18.35,-14.28,-9.20,0,9.20,14.28,18.35]},
};
const round = x => Math.round(x*10000)/10000;
const minus = (a,b) => a.map((v,k)=>v-b[k]);
const plus = (a,b) => a.map((v,k)=>v+b[k]);
const scale = (a,s) => a.map(v=>v*s);
const turn = ([x,y,z],a) => [x,y*Math.cos(a)-z*Math.sin(a),y*Math.sin(a)+z*Math.cos(a)];
const rad = x => x*Math.PI/180;
const deg = x => x*180/Math.PI;
const clean = s => s.replace(/\.\d+$/, '');
const toGame = ([x,y,z]) => [z,y,-x];
function point(m,p) {return toGame([0,1,2].map(k=>m[12+k]+m[k]*p[0]+m[4+k]*p[1]+m[8+k]*p[2]));}
function component(acc,i) {return acc.getElement(i, new Array(acc.getElementSize()));}
function normal(m,n) {
  // All source translations and scales are axis-aligned. Use the inverse transpose.
  const a=toGame([n[0]/m[0],n[1]/m[5],n[2]/m[10]]);
  return scale(a,1/(Math.hypot(...a)||1));
}
function boxMatches(p,b,t=.007) {return p.every((v,k)=>v>=b.low[k]-t && v<=b.high[k]+t);}
function moduleOf(spec,z) {const i=spec.joints.findIndex(x=>z<x);return i<0?spec.joints.length:i;}
function graph(source,spec,anchors) {
  const edges=[-spec.half,...spec.joints,spec.half];
  const centers=edges.slice(1).map((b,i)=>(b+edges[i])/2);
  const pivots=new Map(), partMap=new Map();
  for(const a of anchors.parts) {
    for(const material of a.materials) {
      const key=clean(material);
      if(!partMap.has(key))partMap.set(key,[]);
      partMap.get(key).push(a);
    }
    if(!pivots.has(a.kind)||/pivot|axe et capuchon|moyeu/i.test(a.name)&& !a.name.endsWith('005')) pivots.set(a.kind,a.center);
  }
  const arms={};
  for(const n of source.getRoot().listNodes())if(['PantographLower','PantographUpper','PantographContact'].includes(n.getName())) {
    arms[n.getName()]=point(n.getWorldMatrix(),[0,0,0]);
  }
  const base=arms.PantographLower, knee=arms.PantographUpper, head=arms.PantographContact;
  const lower=minus(knee,base), upper=minus(head,knee);
  const angle=v=>Math.atan2(v[1],-v[2]);
  const lowered1=rad(5), lowered2=rad(175);
  const rest1=lowered1-angle(lower), rest2=lowered2-angle(upper);
  const krest=plus(base,turn(lower,rest1)), hrest=plus(krest,turn(upper,rest2));
  const raised1=spec.half===22?rad(38):angle(lower);
  const raised2=spec.half===22?rad(126):angle(upper);
  const mount=moduleOf(spec,base[2]);
  const panto={module:mount, lower_deg:round(deg(raised1-lowered1)),upper_deg:round(deg((raised2-lowered2)-(raised1-lowered1))),
    head_down_y:round(hrest[1]),head_up_y:round(base[1]+Math.hypot(...lower)*Math.sin(raised1)+Math.hypot(...upper)*Math.sin(raised2))};
  const groups=[];
  for(const node of source.getRoot().listNodes()) {
    if(!node.getMesh())continue;
    const label=node.getParentNode().getName(), world=node.getWorldMatrix();
    for(const prim of node.getMesh().listPrimitives()) {
      const mat=prim.getMaterial(), matName=clean(mat.getName()), pos=prim.getAttribute('POSITION'),norm=prim.getAttribute('NORMAL'),uv=prim.getAttribute('TEXCOORD_0');
      const vertices=Array.from({length:pos.getCount()},(_,i)=>point(world,component(pos,i)));
      const normals=Array.from({length:pos.getCount()},(_,i)=>normal(world,component(norm,i)));
      const tex=uv?Array.from({length:uv.getCount()},(_,i)=>component(uv,i)):null;
      const idx=prim.getIndices().getArray(),buckets=new Map();
      for(let t=0;t<idx.length;t+=3) {
        const ids=[idx[t],idx[t+1],idx[t+2]];
        const p=scale(plus(plus(vertices[ids[0]],vertices[ids[1]]),vertices[ids[2]]),1/3);
        let mod=moduleOf(spec,p[2]),name='body';
        if(label.startsWith('Door_')) {
          const di=spec.doors.reduce((a,v,i)=>Math.abs(v-p[2])<Math.abs(spec.doors[a]-p[2])?i:a,0);
          const leaf=label.includes('Single')?'':(label.endsWith('_R')?'_a':'_b');
          name='door_'+di+'_'+(p[0]>0?'R':'L')+leaf;
          mod=moduleOf(spec,spec.doors[di]);
        } else if(label.startsWith('Pantograph')) {
          mod=mount;
          name=label==='PantographContact'?'panto_head':(['PantographLower','PantographParallel'].includes(label)?'panto_lower':'panto_upper');
        } else if(matName==='Headlamps'||matName==='TailLights') {
          name='em_'+(matName==='Headlamps'?'head_':'tail_')+(p[2]<0?'A':'B');
        } else if(matName==='CabinLights') {
          name='em_interior_'+mod;
        } else if(Math.abs(p[2])>spec.half-2.25) {
          const a=(partMap.get(matName)||[]).find(b=>boxMatches(p,b));
          if(a) name=a.kind;
          else if(/matrice de (la ligne|LED)|girouette C Belle|destination|cartouche noir - affichage voyageurs/i.test(matName) && Math.abs(p[0])<.95 && p[1]>2.5) name='em_dest_'+(p[2]<0?'A':'B');
        }
        const key=mod+'|'+name;
        if(!buckets.has(key))buckets.set(key,{mod,name,mat,list:[]});
        buckets.get(key).list.push(...ids);
      }
      for(const b of buckets.values()) groups.push({...b,vertices,normals,tex});
    }
  }
  return {edges,centers,pivots,groups,panto,base,knee,head,krest,hrest,rest1,rest2,anchors};
}

function compact(g,ids) {
  const remap=new Map(),positions=[],normals=[],uv=[],indices=[];
  for(const id of ids) {
    if(!remap.has(id)) {remap.set(id,remap.size);positions.push(...g.vertices[id]);normals.push(...g.normals[id]);if(g.tex)uv.push(...g.tex[id]);}
    indices.push(remap.get(id));
  }
  return {positions,normals,uv,indices};
}
function writePrimitive(doc,buf,mesh,mat,geo,origin=[0,0,0],angle=0) {
  const {positions:p,normals:n,uv,indices}=geo;
  const pos=new Float32Array(p.length),norm=new Int8Array(n.length);
  for(let i=0;i<p.length;i+=3) {
    pos.set(turn(minus(p.slice(i,i+3),origin),angle),i);
    norm.set(turn(n.slice(i,i+3),angle).map(v=>Math.max(-127,Math.min(127,Math.round(v*127)))),i);
  }
  const make=(a,type)=>doc.createAccessor().setBuffer(buf).setType(type).setArray(a);
  const prim=doc.createPrimitive().setMaterial(mat).setIndices(make(p.length/3<65536?new Uint16Array(indices):new Uint32Array(indices),'SCALAR'))
    .setAttribute('POSITION',make(pos,'VEC3')).setAttribute('NORMAL',make(norm,'VEC3').setNormalized(true));
  if(uv.length)prim.setAttribute('TEXCOORD_0',make(new Float32Array(uv),'VEC2'));
  mesh.addPrimitive(prim);
}
function surfaceOnly(g,tri,spec) {
  const p=g.vertices[tri[0]],q=g.vertices[tri[1]],r=g.vertices[tri[2]];
  const c=[0,1,2].map(k=>(p[k]+q[k]+r[k])/3);
  return Math.abs(c[0])>spec.width*.5-.16||Math.abs(c[2])>spec.half-1.6||c[1]>3.1||c[1]<.35;
}
function chooseFaces(g,spec,level) {
  let ids=g.list;
  if(level===2 && /habillages intérieurs|plinthes gris|sol vinyle|velours|pupitre|poignées|inox brossé|liseré intérieur|socle moulé|polyamide gris|tube.*salon/i.test(g.mat.getName()))return [];
  if(level==='cab') {
    if(g.mod!==0)return [];
    ids=ids.filter((v,i)=>g.vertices[ids[i-i%3]][2]<-spec.half+2.55);
  } else if(level===2||level===1&&g.name==='body') {
    const kept=[];
    for(let i=0;i<ids.length;i+=3) {
      const t=ids.slice(i,i+3);
      if(surfaceOnly(g,t,spec)||(level===1&&/velours|coque.*siège|plancher|sol vinyle/i.test(g.mat.getName())))kept.push(...t);
    }
    ids=kept;
  }
  if(!ids.length)return [];
  if(level===1||level===2){
    const original=Uint32Array.from(ids),pos=Float32Array.from(g.vertices.flat());
    const ratio=level===1?.26:.030;
    const target=Math.max(3,3*Math.floor(ids.length*ratio/3));
    const [reduced]=MeshoptSimplifier.simplify(original,pos,3,target,level===1?.05:.18,['Sparse','Prune']);
    return reduced;
  }
  return ids;
}
function makeMeshNode(doc,parent,name) {
  const mesh=doc.createMesh(name);
  const node=doc.createNode(name).setMesh(mesh);
  parent.addChild(node);return node;
}
function material(doc,name,color) {
  return doc.createMaterial(name).setBaseColorFactor([...color,1]).setDoubleSided(true);
}
function quad(doc,buf,mesh,mat,corners) {
  const a=minus(corners[1],corners[0]),b=minus(corners[2],corners[0]);
  let n=[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];n=scale(n,1/(Math.hypot(...n)||1));
  writePrimitive(doc,buf,mesh,mat,{positions:corners.flat(),normals:Array(4).fill(n).flat(),uv:[0,1,1,1,1,0,0,0],indices:[0,1,2,0,2,3]});
}
function distant(doc,buf,modules,model,spec) {
  const white=material(doc,'Peinture', [.81,.84,.83]),rubber=material(doc,'Jupe',[.065,.07,.07]),glass=material(doc,'Vitrages',[.065,.12,.14]);
  const stripes=[[.77,.035,.07],[.95,.31,.015],[.98,.70,.025],[.5,.67,.06],[.01,.50,.70],[.37,.13,.43]].map((v,i)=>material(doc,'Vinyle '+i,v));
  for(let i=0;i<modules.length;i++){
    const mesh=makeMeshNode(doc,modules[i],'Silhouette').getMesh(),h=(model.edges[i+1]-model.edges[i])/2-.055;
    const endA=i===0,endB=i===modules.length-1, levels=[.18,.40,1.12,2.98,3.49];
    function ring(z,y){
      const nose=(endA&&z<0)||(endB&&z>0);
      const width=spec.width*.5*(nose?.88:1)*(y>3.1?.90:1);
      const slope=nose?(y>1.12?(y-1.12)*.15:0):0;const face=z+(z<0?slope:-slope);
      return [[-width,y,face],[width,y,face]];
    }
    for(let k=0;k<levels.length-1;k++) {
      const a=ring(-h,levels[k]),b=ring(h,levels[k]),c=ring(h,levels[k+1]),d=ring(-h,levels[k+1]);
      const m=k===2?glass:k===0?rubber:white;
      for(let side of [0,1])quad(doc,buf,mesh,m,[a[side],b[side],c[side],d[side]]);
      for(let [edge,lo,hi] of [[endA,a,d],[endB,b,c]])if(edge)quad(doc,buf,mesh,m,[lo[0],lo[1],hi[1],hi[0]]);
    }
    const a=ring(-h,levels[4]),b=ring(h,levels[4]);quad(doc,buf,mesh,white,[a[0],b[0],b[1],a[1]]);
    for(let side of [-1,1])for(let [si,m] of stripes.entries()){
      const x=side*(spec.width*.5+.002),z=(si-3)*.125;
      quad(doc,buf,mesh,m,[[x,.4,z],[x,.4,z+.125],[x,1.11,z+.48],[x,1.11,z+.355]]);
    }
  }
}
// Keep a single imported texture resource per source image across all four LODs.
// glTF permits external images alongside its single embedded geometry buffer.
async function writeWithSharedTextures(doc, file) {
  const bytes = Buffer.from(await io.writeBinary(doc));
  const n = bytes.readUInt32LE(12), json = JSON.parse(bytes.toString('utf8', 20, 20+n));
  const bin = bytes.subarray(28+n), chunks = [];
  let length = 0;
  const images = new Set();
  for (const img of json.images ?? []) {
    const view = json.bufferViews[img.bufferView];
    const data = bin.subarray(view.byteOffset || 0, (view.byteOffset || 0)+view.byteLength);
    const basename = crypto.createHash('sha256').update(data).digest('hex').slice(0,20);
    const suffix = img.mimeType === 'image/png' ? '.png' : '.jpg';
    img.uri = 'textures/' + basename + suffix;
    const dest = path.join(path.dirname(file),img.uri);
    await fs.mkdir(path.dirname(dest), {recursive:true});
    await fs.writeFile(dest,data);
    images.add(img.bufferView);delete img.bufferView;delete img.mimeType;
  }
  const remap=new Map(),views=[];
  for(const [index,view] of json.bufferViews.entries()){
    if(images.has(index))continue;
    const start=view.byteOffset||0,data=bin.subarray(start,start+view.byteLength);
    remap.set(index,views.length);views.push({...view,byteOffset:length});
    chunks.push(data);length+=data.length;
    const pad=(4-length%4)%4;
    if(pad){chunks.push(Buffer.alloc(pad));length+=pad;}
  }
  json.bufferViews=views;json.buffers[0].byteLength=length;
  for(const a of json.accessors)if(a.bufferView!==undefined)a.bufferView=remap.get(a.bufferView);
  const text=Buffer.from(JSON.stringify(json)),jsonLen=Math.ceil(text.length/4)*4,header=Buffer.alloc(20),jsonChunk=Buffer.alloc(jsonLen,32),binaryHeader=Buffer.alloc(8);
  text.copy(jsonChunk);header.write('glTF');header.writeUInt32LE(2,4);header.writeUInt32LE(28+jsonLen+length,8);
  header.writeUInt32LE(jsonLen,12);header.write('JSON',16);binaryHeader.writeUInt32LE(length);binaryHeader.write('BIN',4);
  await fs.writeFile(file,Buffer.concat([header,jsonChunk,binaryHeader,...chunks]));
}
async function exportLevel(source,model,spec,level,file) {
  const d=new Document(),buf=d.createBuffer(),scene=d.createScene('Farcy'),materialMap=copyToDocument(d,source,source.getRoot().listMaterials());
  const modules=[],cache=new Map(),origins=new Map();
  const named=(parent,name,origin,parentOrigin)=>{const n=d.createNode(name).setTranslation(minus(origin,parentOrigin));parent.addChild(n);return n;};
  for(let i=0;i<model.centers.length;i++){
    const name='module_'+String(i).padStart(2,'0'),o=[0,0,model.centers[i]];
    modules.push(level==='cab'?scene:named(scene,name,o,[0,0,0]));
  }
  if(level===3) distant(d,buf,modules,model,spec);
  else {
    if(level!=='cab') {
      const i=model.panto.module,center=[0,0,model.centers[i]];
      const base=named(modules[i],'panto_base',model.base,center);
      const lower=named(base,'panto_lower',model.base,model.base);
      const upper=named(lower,'panto_upper',model.krest,model.base);
      const head=named(upper,'panto_head',model.hrest,model.krest);
      for(const [name,n,o] of [['panto_lower',lower,model.base],['panto_upper',upper,model.knee],['panto_head',head,model.head]]){
        n.setMesh(d.createMesh(name));cache.set(i+'|'+name,n);origins.set(i+'|'+name,o);
      }
    }
    const signPoints=new Map();
    for(const g of model.groups) {
      // The cab occupies the lead module's local frame just as in the actual game rig.
      const ids=chooseFaces(g,spec,level);
      if(!ids.length)continue;
      let name=g.name;
      if(level==='cab' && g.mat.getName()==='Pupitre 305 · écran service')name='screen_info';
      if(level==='cab' && g.mat.getName()==='Pupitre 305 · écran vitesse')name='screen_speed';
      if(level!=='cab' && name.startsWith('ctl_'))name='body';
      if(level==='cab' && name.startsWith('em_dest'))continue;
      const key=g.mod+'|'+name,center=[0,0,model.centers[g.mod]];
      if(!cache.has(key)) {
        const node=makeMeshNode(d,modules[g.mod],name);
        const origin=model.pivots.get(name)??center;
        node.setTranslation(minus(origin,center));cache.set(key,node);origins.set(key,origin);
      }
      const node=cache.get(key),origin=origins.get(key);
      const geo=compact(g,ids);
      const angle=name==='panto_lower'?model.rest1:name==='panto_upper'?model.rest2:0;
      const mat=materialMap.get(g.mat);
      if(mat.getAlphaMode()==='BLEND' && /feuilleté|verre latéral teinté|interieur incolore|intérieur incolore/i.test(mat.getName())){
        if(level!=='cab')mat.setBaseColorFactor([.115,.175,.166,/feuilleté/i.test(mat.getName())?.42:.52]).setMetallicFactor(.52).setRoughnessFactor(.045);
        if(level==='cab')mat.setBaseColorFactor([.65,.83,.88,.12]).setMetallicFactor(.05).setRoughnessFactor(.045);
      }
      writePrimitive(d,buf,node.getMesh(),mat,geo,origin,angle);
      if(name.startsWith('em_dest')){
        const pts=signPoints.get(name)||[];
        for(let i=0;i<geo.positions.length;i+=3)pts.push(geo.positions.slice(i,i+3));signPoints.set(name,pts);
      }
    }
    for(const [name,pts] of signPoints){
      const o=[0,1,2].map(k=>pts.reduce((a,v)=>a+v[k],0)/pts.length);o[0]=0;
      const front=name.endsWith('_A'),i=front?0:modules.length-1;
      o[2]=pts.reduce((best,p)=>front?Math.min(best,p[2]):Math.max(best,p[2]),o[2])+(front?-.009:.009);
      const anchor=named(modules[i],name.replace('em_dest','sign_dest'),o,[0,0,model.centers[i]]);
      if(!front)anchor.setRotation([0,1,0,0]);
    }
    if(level==='cab') {
      const center=[0,0,model.centers[0]];
      named(scene,'cam_driver',[.02,1.81,-spec.half+1.94],center);
      const missing=['notch','emergency','doors','horn','pantograph','reverser','sand','headlights','wiper','mirrors','autopilot'].filter(a=>!cache.has('0|ctl_'+a));
      // Auxiliary game commands on the simulated training panel. Keep its extra
      // switches distinct from controls documented in the Blender references.
      const switchMat=material(d,'Commandes auxiliaires',[.045,.085,.092]);
      for(let i=0;i<missing.length;i++){
        const key=d.createNode('ctl_'+missing[i]);scene.addChild(key);
        key.setTranslation(minus([-.34+i*.07,1.37,-spec.half+1.19],center));
        quad(d,buf,key.setMesh(d.createMesh('Interrupteur')).getMesh(),switchMat,[[-.023,0,.022],[.023,0,.022],[.023,.008,-.022],[-.023,.008,-.022]]);
      }
      if(!cache.has('0|screen_info')){
        const screen=makeMeshNode(d,scene,'screen_info');screen.setTranslation(minus([.02,1.48,-spec.half+.95],center));
        quad(d,buf,screen.getMesh(),material(d,'Afficheur de conduite',[.025,.035,.04]),[[-.15,-.045,.024],[.15,-.045,.024],[.15,.045,-.025],[-.15,.045,-.025]]);
      }
    }
  }
  const total=d.getRoot().listMeshes().reduce((s,m)=>s+m.listPrimitives().reduce((a,p)=>a+p.getIndices().getCount()/3,0),0);
  await d.transform(prune({keepLeaves:true,keepAttributes:true}));
  // glTF normals are core FLOAT; normals above are compact signed vectors in memory.
  for(const a of d.getRoot().listAccessors())if(a.getArray() instanceof Int8Array){
    a.setArray(Float32Array.from(a.getArray(),n=>n/127)).setNormalized(false);
  }
  await writeWithSharedTextures(d,file);return total;
}
const entries={};
for(const [code,spec] of Object.entries(specs)){
  const source=await io.read(path.join(sourceDir,code+'.glb'));
  const model=graph(source,spec,references[code]),dir=path.join(outputDir,code);
  await fs.mkdir(dir,{recursive:true});
  const lengths=model.edges.slice(1).map((edge,i)=>round(edge-model.edges[i]));
  const entry={dir:'farcy_2027/'+code,name:'Citadis '+code+' Irigo'+(code==='405'?' · étude fictive':''),length_m:spec.half*2,width_m:spec.width,
    modules:lengths,doors:spec.doors.length,door_centers:spec.doors,single_doors:code==='302'?[0,spec.doors.length-1]:[],single_forward:code==='302'?[0]:[],
    panto:model.panto,sign:{width_m:1.55},wiper:{axis:'z',sweep_deg:70,period_s:1.7},lods:{},farcy:true,
    seats:references[code].seats.filter((p,i,list)=>!list.slice(0,i).some(q=>Math.abs(p[0]-q[0])<.17&&Math.abs(p[2]-q[2])<.21))};
  for(const level of [0,1,2,3,'cab']){
    const name=level==='cab'?'cab.glb':'lod'+level+'.glb';
    const tris=await exportLevel(source,model,spec,level,path.join(dir,name));
    console.log(code,name,tris);
    if(level==='cab')entry.cab={file:name,tris};
    else entry.lods['LOD'+level]={file:name,tris};
  }
  entry.lods.LOD0.mobile_file='lod1.glb';
  entries[spec.id]=entry;
}
await fs.writeFile(path.join(outputDir,'manifest.json'),JSON.stringify({version:1,variants:entries},null,2)+'\n');
