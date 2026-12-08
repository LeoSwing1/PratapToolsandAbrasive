'use client';
import {useEffect,useRef} from 'react';
// Procedural, Astro-inspired orbital light. No textures, third-party requests or business state.
export const orbitalFragment=`
precision mediump float;
uniform vec2 resolution;
uniform vec2 pointer;
uniform float time;
void main(){
 vec2 uv=gl_FragCoord.xy/resolution;
 vec2 p=(uv-vec2(.76,.5))*vec2(resolution.x/resolution.y,1.);
 p-=pointer*.055;
 float a=atan(p.y,p.x);float r=length(p);
 float wave=.018*sin(a*3.+time)+.008*sin(a*7.-time*.6);
 float band=exp(-pow(abs((r-.31-wave)*21.),2.));
 float ring=exp(-abs(r-.315-wave)*130.);
 float outer=exp(-abs(r-.40-.018*sin(a*2.+time*.4))*85.);
 float sheen=.5+.5*cos(a*2.8-time*.75);
 vec3 c=vec3(.025,.045,.075);
 c+=vec3(.055,.12,.22)*exp(-r*r*4.);
 c+=vec3(.12,.34,.48)*band*(.32+.68*sheen);
 c+=vec3(.53,.71,.78)*ring*(.22+.78*sheen);
 c+=vec3(.48,.23,.075)*outer*(.25+.75*cos(a-time)*cos(a-time));
 c+=vec3(.16,.08,.025)*exp(-abs(p.y+.18-.055*sin(p.x*7.+time))*11.)*exp(-abs(p.x)*2.5);
 float fade=smoothstep(.05,.63,uv.x);
 c=mix(vec3(.035,.052,.082),c,fade);
 gl_FragColor=vec4(c,1.);
}`;
export default function Aurora({paused=false}:{paused?:boolean}={}){
 const ref=useRef<HTMLCanvasElement>(null);
 useEffect(()=>{
  const canvas=ref.current;if(!canvas)return;
  const motion=window.matchMedia('(prefers-reduced-motion: reduce)');
  if(motion.matches||paused)return;
  const gl=canvas.getContext('webgl',{alpha:false,antialias:false,powerPreference:'low-power'});if(!gl)return;
  const program=gl.createProgram(),buffer=gl.createBuffer(),shaders:WebGLShader[]=[];
  let raf=0,visible=true,disposed=false,last=0,observer:IntersectionObserver|undefined;
  let mx=0,my=0,x=0,y=0;const host=canvas.parentElement;
  function pointer(e:PointerEvent){const b=host?.getBoundingClientRect();if(b&&b.width&&b.height){mx=(e.clientX-b.left)/b.width-.5;my=.5-(e.clientY-b.top)/b.height;}}
  function resetPointer(){mx=0;my=0;}
  function cleanup(){if(disposed)return;disposed=true;cancelAnimationFrame(raf);observer?.disconnect();document.removeEventListener('visibilitychange',visibility);motion.removeEventListener('change',visibility);canvas?.removeEventListener('webglcontextlost',lost);host?.removeEventListener('pointermove',pointer);host?.removeEventListener('pointerleave',resetPointer);shaders.forEach(s=>gl?.deleteShader(s));gl?.deleteProgram(program);gl?.deleteBuffer(buffer);if(canvas)canvas.style.opacity='0';}
  function lost(e:Event){e.preventDefault();cleanup();}
  function compile(type:number,source:string){const s=gl!.createShader(type);if(!s)throw Error('Shader allocation failed');shaders.push(s);gl!.shaderSource(s,source);gl!.compileShader(s);if(!gl!.getShaderParameter(s,gl!.COMPILE_STATUS))throw Error(gl!.getShaderInfoLog(s)||'Shader compilation failed');gl!.attachShader(program!,s);}
  function visibility(){cancelAnimationFrame(raf);if(!disposed&&visible&&!document.hidden&&!motion.matches)raf=requestAnimationFrame(draw);else if(canvas)canvas.style.opacity='0';}
  let resolution:WebGLUniformLocation|null=null,clock:WebGLUniformLocation|null=null,mouse:WebGLUniformLocation|null=null;
  function draw(now:number){if(disposed)return;if(now-last>=32){last=now;const w=Math.max(1,Math.min(1200,Math.round(canvas!.clientWidth))),h=Math.max(1,Math.min(600,Math.round(canvas!.clientHeight*w/Math.max(1,canvas!.clientWidth))));if(canvas!.width!==w||canvas!.height!==h){canvas!.width=w;canvas!.height=h;}x+=(mx-x)*.08;y+=(my-y)*.08;gl!.viewport(0,0,w,h);gl!.uniform2f(resolution,w,h);gl!.uniform1f(clock,(now%600000)*.00025);gl!.uniform2f(mouse,x,y);gl!.drawArrays(gl!.TRIANGLES,0,3);canvas!.style.opacity='1';}raf=requestAnimationFrame(draw);}
  try{if(!program||!buffer)throw Error();compile(gl.VERTEX_SHADER,'attribute vec2 position;void main(){gl_Position=vec4(position,0.,1.);}');compile(gl.FRAGMENT_SHADER,orbitalFragment);gl.linkProgram(program);if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error();gl.useProgram(program);resolution=gl.getUniformLocation(program,'resolution');clock=gl.getUniformLocation(program,'time');mouse=gl.getUniformLocation(program,'pointer');gl.bindBuffer(gl.ARRAY_BUFFER,buffer);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),gl.STATIC_DRAW);const pos=gl.getAttribLocation(program,'position');gl.enableVertexAttribArray(pos);gl.vertexAttribPointer(pos,2,gl.FLOAT,false,0,0);if(typeof IntersectionObserver!=='undefined'){observer=new IntersectionObserver(entries=>{visible=entries[0]?.isIntersecting??false;visibility()});observer.observe(canvas);}document.addEventListener('visibilitychange',visibility);motion.addEventListener('change',visibility);canvas.addEventListener('webglcontextlost',lost);host?.addEventListener('pointermove',pointer);host?.addEventListener('pointerleave',resetPointer);visibility();}catch{cleanup();}
  return cleanup;
 },[paused]);
 return <canvas ref={ref} className="pt-aurora" aria-hidden="true"/>;
}
