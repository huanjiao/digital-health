'use strict';
const q=s=>document.querySelector(s);
const all=s=>Array.from(document.querySelectorAll(s));
const menu=q('#menu'), nav=q('#navigation');
function toggleMenu(open) {
  menu.setAttribute('aria-expanded',String(open));
  nav.classList.toggle('is-open',open);
}
menu.addEventListener('click',()=>toggleMenu(!nav.classList.contains('is-open')));
document.addEventListener('click',e=>{ if(!menu.contains(e.target)) toggleMenu(false) });
document.addEventListener('keydown',e=>{
  if(e.key==='Escape' && nav.classList.contains('is-open')) {toggleMenu(false);menu.focus()}
});
document.addEventListener('focusin',e=>{
  if(!q('.mast-inner').contains(e.target))toggleMenu(false);
});
menu.addEventListener('keydown',e=>{
  if(e.key==='Tab' && !e.shiftKey && nav.classList.contains('is-open')){
    e.preventDefault(); nav.querySelector('a').focus();
  }
});
nav.addEventListener('keydown',e=>{
  if(e.key==='Tab' && !e.shiftKey && nav.classList.contains('is-open') && e.target===nav.lastElementChild){
    toggleMenu(false);e.preventDefault();menu.focus();
  }
});
function choose(controls,panels,attribute,match){
  const buttons=all(controls);
  for(const button of buttons)button.addEventListener('click',()=>{
    for(const b of buttons)b.setAttribute('aria-pressed',String(b===button));
    for(const panel of all(panels))panel.hidden=panel.dataset[match]!==button.dataset[attribute];
  });
}
choose('[data-pick]','[data-figure]','pick','figure');
choose('[data-for]','[data-copy]','for','copy');
if(q('#series')){
  const data=JSON.parse(q('#series').textContent);
  const group=q('#group'), bin=q('#bin'), area=q('#plotArea'), dots=q('#dots');
  const fmt=n=>n.toLocaleString('en-US');
  const x=i=>12+13*i;
  let current,mid,unit,bins=[];
  const seen=new IntersectionObserver(entries=>{
    if(entries.some(e=>e.isIntersecting)){
      dots.classList.add('reveal');
      seen.disconnect();
    }
  },{threshold:.32});
  function select(k){
    k=Math.max(0,Math.min(k,42));
    bin.value=String(k);
    for(const [i,g] of bins.entries()){
      g.setAttribute('fill',i===k?'#fff':i===mid?'#e2ecff':'#99bbff');
      g.setAttribute('opacity',i===k||i===mid?'1':'.92');
    }
    const n=current.counts[k], name=k===42?'56+':(k+14)+'–<'+(k+15);
    const label=fmt(n)+(n===1?' adult':' adults');
    q('#value').textContent='BMI '+name+' · '+label;
    bin.setAttribute('aria-valuetext','BMI '+(k===42?'56 and above':(k+14)+' to under '+(k+15))+', '+label);
    q('#locator').setAttribute('x',x(k)-5.5);
  }
  function draw(){
    current=data[group.selectedIndex];
    const {counts,median,n}=current;
    unit=[16,5,6,8][group.selectedIndex];
    mid=Math.floor(median)-14;
    const y=j=>283-10.55*j;
    const mY=y(Math.ceil(counts[mid]/unit)-1)-8;
    const mX=x(mid);
    let svg='<svg viewBox="0 0 570 330" width="570" height="330" xmlns="http://www.w3.org/2000/svg">';
    counts.forEach((count,i)=>{
      const h=count/unit;
      svg+='<g class="bin" style="--stagger:'+i*9+'ms">';
      for(let j=0;j<Math.ceil(h);j++){
        const r=(4.4*Math.sqrt(Math.min(1,h-j))).toFixed(2);
        svg+='<circle cx="'+x(i)+'" cy="'+y(j).toFixed(2)+'" r="'+r+'"/>';
      }
      svg+='</g>';
    });
    svg+='<path stroke="white" stroke-width="1.3" fill="none" d="M'+mX+' '+mY+'V18h49"/><circle cx="'+mX+'" cy="'+mY+'" r="2.7" fill="white"/>';
    svg+='<path d="M4 295H566" stroke="#84a8ff"/><rect id="locator" y="293" width="11" height="4" fill="white"/>';
    for(const k of [15,20,25,30,35,40,45,50,56]){
      svg+='<text x="'+(k===56?551:x(k-14))+'" y="323" font-size="19" fill="#fff" text-anchor="middle">'+(k===56?'56+':k)+'</text>';
    }
    dots.innerHTML=svg+'</svg>';
    bins=all('#dots .bin');
    q('#median').style.left=(mX+56)/5.7+'%';
    q('#median').textContent='Median '+median.toFixed(1);
    q('#dotkey').textContent='1 full dot = '+unit+' adults';
    q('#sample').textContent=fmt(n)+' adults · Median '+median.toFixed(1);
    select(mid);
  }
  draw();seen.observe(dots);
  group.addEventListener('change',draw);
  bin.addEventListener('input',()=>select(bin.valueAsNumber));
  function point(e){
    const box=area.getBoundingClientRect();
    select(Math.round(((e.clientX-box.left)*570/box.width-12)/13));
  }
  bin.addEventListener('pointermove',e=>{if(e.pointerType==='mouse' && !e.buttons)point(e)});
  bin.addEventListener('click',e=>{if(e.detail)point(e)});
  for(const b of all('[data-filter]')) b.addEventListener('click',()=>{
    const t=b.dataset.filter;
    for(const btn of all('[data-filter]'))btn.setAttribute('aria-pressed',String(b===btn));
    for(const item of all('[data-tool]'))item.hidden=t!=='All'&&t!==item.dataset.tool;
    const n=all('[data-tool]:not([hidden])').length;
    q('#filter-status').textContent=n+(n===1?' project':' projects')+' shown';
  });
}
if(q('#zoom')){
  const modal=q('dialog');
  q('#zoom').addEventListener('click',()=>{
    const current=q('[data-figure]:not([hidden]) img');
    const img=modal.querySelector('img');
    img.alt=current.alt;img.src=current.src;
    modal.showModal();
  });
  q('.close').addEventListener('click',()=>modal.close());
  modal.addEventListener('click',e=>{if(e.target===modal)modal.close()});
}
