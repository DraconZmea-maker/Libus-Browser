(()=>{
if(globalThis.libus)return;
let stack=[],selection=null,cancel=null;
document.addEventListener('selectionchange',()=>{
 const s=getSelection();if(s.rangeCount&&!s.isCollapsed)selection=s.getRangeAt(0).cloneRange();
});
const path=n=>{
 let a=[];
 while(n&&n!==document.body){
  if(n.id){a.unshift('#'+CSS.escape(n.id));return a.join('>')}
  if(!n.parentElement)return '';
  a.unshift(':nth-child('+(1+[...n.parentElement.children].indexOf(n))+')');n=n.parentElement;
 }
 return 'body>'+a.join('>');
};
function choose(){
 if(cancel)cancel();
 return new Promise(resolve=>{
  let active,prev,timer;
  function clear(){if(active)active.style.outline=prev;active=null}
  function mark(e){
   clear();let n=e.target;
   if(!n.style||[document.body,document.documentElement].includes(n))return;
   active=n;prev=n.style.outline;n.style.outline='3px solid #6959ff';
  }
  function finish(n){
   clear();clearTimeout(timer);cancel=null;
   window.removeEventListener('pointerdown',mark,true);
   window.removeEventListener('click',click,true);resolve(n)
  }
  function click(e){e.preventDefault();e.stopImmediatePropagation();mark(e);const n=active;setTimeout(()=>finish(n),180)}
  cancel=()=>finish(null);timer=setTimeout(cancel,20000);
  window.addEventListener('pointerdown',mark,true);
  window.addEventListener('click',click,true);
 })
}
async function vanish(n,fx){
 if(matchMedia('(prefers-reduced-motion: reduce)').matches)return;
 const r=n.getBoundingClientRect();
 const colors=['#8c78ff','#36d5f3','#ffb9ec','#fff'];
 if([0,2,4].includes(fx)){
  for(let i=0;i<42;i++){
   const p=document.createElement('i'),x=Math.random(),y=Math.random();
   p.style.cssText='position:fixed;pointer-events:none;z-index:2147483647;left:'+(r.left+x*r.width)+'px;top:'+(r.top+y*r.height)+'px;background:'+(fx===2?'hsl('+Math.random()*48+' 98% 56%)':colors[i%4])+';width:7px;height:7px;border-radius:50%';
   if(fx===4)p.style.cssText+=';width:17px;height:16px;border-radius:0;clip-path:polygon(5% 10%,95% 40%,20% 95%)';
   document.documentElement.append(p);
   const dx=(x-.5)*140,dy=fx===2?-115:fx===4?115:(y-.6)*170;
   p.animate([{opacity:1},{transform:'translate('+dx+'px,'+dy+'px) rotate(260deg) scale(.1)',opacity:0}],{duration:420+Math.random()*340,easing:'ease-out'}).finished.then(()=>p.remove(),()=>p.remove());
  }
 }
 const end={opacity:0,filter:fx===2?'brightness(3) sepia(1)':'blur(6px)',transform:fx===3?'scale(0.01)':'scale(.96)'};
 if(fx===2)end.clipPath='inset(0 0 100% 0)';
 await n.animate([{opacity:1},end],{duration:420,easing:'ease-in'}).finished.catch(()=>{});
}
function textRange(root,start,length){
 const w=document.createTreeWalker(root,NodeFilter.SHOW_TEXT);let count=0,r=document.createRange(),ready=false;
 while(w.nextNode()){
  const n=w.currentNode,len=n.length;
  if(!ready&&count+len>=start){r.setStart(n,start-count);ready=true}
  if(ready&&count+len>=start+length){r.setEnd(n,start+length-count);return r}
  count+=len;
 }
}
async function apply(n,o,live){
 const original=n.getAttribute('style');
 const restore=()=>original===null?n.removeAttribute('style'):n.setAttribute('style',original);
 let undo=restore;
 if(o.mode==='text'){
  const r=textRange(n,o.start,o.length);
  if(!r||r.toString()!==o.value)return false;
  const span=document.createElement('span');span.append(r.extractContents());r.insertNode(span);
  if(live)await vanish(span,o.fx);
  span.style.display='none';undo=()=>span.replaceWith(...span.childNodes)
 }else if(o.mode==='hide'){
  if(live)await vanish(n,o.fx);
  n.style.setProperty('display','none','important')
 }else if(o.mode==='replace'||o.mode==='image'){
  const next=o.mode==='image'?new Image():document.createElement('span');
  if(o.mode==='image'){next.src=o.value;next.style.maxWidth='100%'}else next.textContent=o.value;
  n.replaceWith(next);undo=()=>next.replaceWith(n)
 }else if(o.mode==='paint'){
  n.style.setProperty('color',o.color,'important');n.style.setProperty('background-color',o.bg,'important');
  n.style.setProperty('font-family',o.font,'important');n.style.setProperty('font-size',o.size+'px','important')
 }else if(o.mode==='move'){
  n.style.setProperty('translate',o.x+'px '+o.y+'px','important')
 }else return false;
 stack.push({undo,id:o.id});return true
}
globalThis.libus={
 async edit(o){
  if(o.mode==='undo'){const last=stack.pop();if(!last)throw Error('Нечего отменять');last.undo();return {undo:last.id}}
  let n;
  if(o.mode==='text'){
   const s=getSelection(),r=s.rangeCount&&!s.isCollapsed?s.getRangeAt(0):selection;
   if(!r||r.collapsed||!r.startContainer.isConnected)throw Error('Сначала выдели текст');
   n=r.commonAncestorContainer;if(n.nodeType!==1)n=n.parentElement;
   const before=document.createRange();before.selectNodeContents(n);before.setEnd(r.startContainer,r.startOffset);
   o.start=before.toString().length;o.value=r.toString();o.length=o.value.length;
   s.removeAllRanges();selection=null;
  }else n=await choose();
  if(!n)return null;
  if(n.closest('input,textarea,select,[contenteditable=true]'))throw Error('Поля ввода не редактируются');
  if(o.mode==='shot'){
   const r=n.getBoundingClientRect();return {x:r.x+scrollX,y:r.y+scrollY,w:r.width,h:r.height,width:document.documentElement.scrollWidth}
  }
  o.selector=n===document.body?'body':path(n);
  if(!await apply(n,o,true))throw Error('Элемент изменился');
  return {rule:JSON.stringify(o)}
 },
 async replay(items){for(const item of items){try{let o=JSON.parse(item),n=document.querySelector(o.selector);if(n)await apply(n,o,false)}catch{}}}
};
})();
