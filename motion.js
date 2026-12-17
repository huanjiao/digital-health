/* Homepage enhancements; all content and links also work without this layer. */
(() => {
  'use strict';
  const root = document.documentElement;
  const button = document.querySelector('#motion');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const animations = new Set();
  let paused = false, active = false, updatePortrait = () => {};
  try { paused = localStorage.getItem('portfolio-motion') === 'paused'; } catch {}

  function setMotion() {
    active = !reduced.matches && !paused;
    root.classList.toggle('still', !active);
    root.classList.toggle('moving', active);
    button.hidden = reduced.matches;
    button.querySelector('span').textContent = active ? 'Pause motion' : 'Resume motion';
    if (!active) animations.forEach(animation => animation.cancel());
    updatePortrait();
  }
  button.addEventListener('click', () => {
    paused = !paused;
    try { localStorage.setItem('portfolio-motion', paused ? 'paused' : 'on'); } catch {}
    setMotion();
  });
  reduced.addEventListener('change', setMotion);
  setMotion();
  matchMedia('(max-width: 47rem)').addEventListener('change', () => {
    document.getElementById('navigation').classList.remove('is-open');
    document.getElementById('menu').setAttribute('aria-expanded', 'false');
  });

  function animate(el, frames, duration, delay = 0) {
    if (!active || !el.animate || el.matches(':focus-within')) return;
    const a = el.animate(frames, { duration, delay, easing:'cubic-bezier(.18,.8,.22,1)', fill:'backwards' });
    animations.add(a);
    a.onfinish = a.oncancel = () => animations.delete(a);
  }
  document.addEventListener('focusin', e => {
    if (e.target.matches(':focus-visible')) {
      animations.forEach(a => { if (a.effect.target.contains(e.target)) a.cancel(); });
    }
  });
  const path = document.querySelector('.pv-path');
  const trace = path.cloneNode();
  trace.setAttribute('class','trace');
  path.after(trace);
  const seen = new WeakSet();
  const observe = new IntersectionObserver(entries => {
    let delay = 0;
    for (const {target: el, isIntersecting: visible} of entries) {
      const preview = el.matches('.pv-graph');
      if (preview) el.classList.toggle('in-view', visible);
      if (!visible || seen.has(el)) continue;
      seen.add(el);
      if (!preview) observe.unobserve(el);
      const from = preview ? 'perspective(850px) rotateX(12deg) translateY(48px) scale(.9)' : 'translateY(40px)';
      animate(el, [{opacity:.08, transform:from},{opacity:1,transform:'none'}], 730, delay);
      delay = Math.min(delay + 75, 220);
    }
  }, {rootMargin:'0px 0px -3% 0px'});
  document.querySelectorAll('.research-copy,.plot,#cs-heading,.pv-copy,.pv-graph,.work-head,.catalog article,.sql,.bio>div')
    .forEach(el => observe.observe(el));

  // Tiny Design segmented selector: measure the actual button, including when the row wraps.
  const filters = document.querySelector('.filters');
  const thumb = document.createElement('span');
  thumb.className = 'selection';
  thumb.setAttribute('aria-hidden','true');
  filters.append(thumb);
  function align() {
    const b = filters.querySelector('[aria-pressed=true]');
    const rect = b.getBoundingClientRect(), base = filters.getBoundingClientRect();
    thumb.style.width = rect.width + 'px';
    thumb.style.height = rect.height + 'px';
    thumb.style.transform = 'translate(' + (rect.left-base.left-filters.clientLeft) +
      'px,' + (rect.top-base.top-filters.clientTop) + 'px)';
    filters.classList.add('enhanced');
  }
  align();
  const resize = new ResizeObserver(align);
  resize.observe(filters);
  filters.querySelectorAll('button').forEach(b => resize.observe(b));
  filters.addEventListener('click', e => {
    if (!e.target.closest('button')) return;
    const from = {transform:thumb.style.transform,width:thumb.style.width};
    align();
    animate(thumb,[from,{transform:thumb.style.transform,width:thumb.style.width}],360);
    document.querySelectorAll('.catalog article:not([hidden])').forEach((card,i) => {
      seen.add(card);
      card.getAnimations().forEach(a => a.cancel());
      animate(card,[{transform:'translateY(20px) scale(.96)',opacity:.15},{transform:'none',opacity:1}],460,i*40);
    });
  });
  document.querySelectorAll('.art').forEach(el => {
    el.addEventListener('pointermove', e => {
      if (!active || e.pointerType === 'touch') return;
      const rect = el.getBoundingClientRect();
      el.style.setProperty('--mx',e.clientX-rect.left+'px');
      el.style.setProperty('--my',e.clientY-rect.top+'px');
    });
  });
  // The canvas is optional. Keep the original image visible until the first successful frame.
  const portrait = document.querySelector('.portrait');
  const image = portrait.querySelector('img');
  const canvas = portrait.querySelector('canvas');
  function setup() {
    if (!image.naturalWidth) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    const size = canvas.width;
    const layer = document.createElement('canvas');
    layer.width = layer.height = size;
    const ink = layer.getContext('2d');
    ink.drawImage(image,0,0,size,size);
    let pixels;
    try { pixels = ink.getImageData(0,0,size,size); } catch { return; }

    // Sample the original halftone only once. Drive the loose particles from ink locations.
    const data = pixels.data, particles = [];
    for (let i=0; i<data.length; i+=4) {
      const x = (i/4)%size, y = Math.floor(i/4/size);
      const k = (1-data[i]/255) * data[i+3]/255;
      if (k < .08) { data[i+3] = 0; continue; }
      const rim = Math.min(1,x/88,(size-x)/88,y/56,(size-y)/90);
      const shine = Math.max(0,1-Math.abs(x/size-.34+y/size*.21)*1.6);
      data[i] = 16 + shine*110;
      data[i+1] = 90 + shine*126;
      data[i+2] = 255;
      data[i+3] = 255*k*rim;
      if (Math.random()<.004 && k>.4) {
        particles.push({x,y,phase:Math.random(),r:Math.random()*2+.65,drift:(Math.random()-.53)*385});
      }
    }
    ink.putImageData(pixels,0,0);
    pixels = null;
    const aim = {x:size*.54,y:size*.44,force:0};
    let px=aim.x, py=aim.y, power=0, pulse=-9, originX=0, originY=0;
    let time=active ? .24 : 2.4, last=0, request=0, visible=false;
    const point = e => {
      const box = canvas.getBoundingClientRect();
      aim.x = (e.clientX-box.left)*size/box.width;
      aim.y = (e.clientY-box.top)*size/box.height;
    };
    portrait.addEventListener('pointermove', e => {
      if (active && e.pointerType!=='touch') { point(e); aim.force=1; }
    });
    portrait.addEventListener('pointerleave',()=>{aim.force=0;});
    portrait.addEventListener('pointerdown',e=>{
      if (!active) return;
      point(e);
      originX=aim.x;originY=aim.y;pulse=time;
    });

    function paint(t) {
      const blend = Math.min(1,t/1.8);
      const travel = (t%8)/8;
      const wave = travel*2100-520;
      const age = t-pulse;
      const ox = 11*Math.cos(t*.81) + .036*(px-525)*power;
      const oy = 13*Math.sin(t*.92) + .034*(py-525)*power;
      ctx.clearRect(0,0,size,size);
      ctx.save();
      ctx.translate(ox,oy);
      // A ribbon of light sweeps through the dots. Displacement falls off near the face.
      const strip = 7;
      for(let y=0; y<size; y+=strip){
        const v = y/size;
        const phase = Math.min(1,Math.max(0,(blend-v*.34)*1.53));
        const scatter = (1-phase)**3;
        const flare = Math.exp(-(((y-wave)/125)**2));
        const bend = Math.sin((y-wave)/58)*flare*13;
        const shift = scatter*(460+270*Math.cos(v*29)+95*Math.sin(v*238));
        ctx.globalAlpha = Math.min(1, phase*3);
        ctx.drawImage(layer,0,y,size,strip,shift+bend,y,size,strip);
      }
      ctx.globalCompositeOperation='source-atop';
      const band = ctx.createLinearGradient(0,wave-176,0,wave+176);
      band.addColorStop(0,'#4ca9ff00');band.addColorStop(.5,'#e3fcffab');band.addColorStop(1,'#4ca9ff00');
      ctx.globalAlpha=1;ctx.fillStyle=band;ctx.fillRect(0,0,size,size);
      if (power>.02){
        const light=ctx.createRadialGradient(px,py,0,px,py,220);
        light.addColorStop(0,'#ffffff');light.addColorStop(1,'#62dfff00');
        ctx.globalAlpha=power;ctx.fillStyle=light;ctx.fillRect(px-220,py-220,440,440);
      }
      ctx.restore();
      // Loose dots reconnect to the head at the end of every drift cycle.
      for (const p of particles) {
        const f = (p.phase+t*(.12+.03*p.r))%1;
        const distance = (1-blend)**2*520 + f*f*395;
        let x=p.x+ox+distance*(p.x<340?-.7:1), y=p.y+oy+p.drift*f+24*Math.sin(f*6+p.phase*9);
        if(power>.01){
          const dx=x-px,dy=y-py;
          const push=power*Math.max(0,1-Math.hypot(dx,dy)/170)*1.75;
          x+=dx*push; y+=dy*push;
        }
        if(age<1.45){
          const dx=x-originX,dy=y-originY;
          const kick=Math.exp(-(((Math.hypot(dx,dy)-age*730)/130)**2))*(1-age/1.45);
          x+=dx*kick*.38;y+=dy*kick*.38;
        }
        const edge = Math.min(1,x/70,(size-x)/85,y/80,(size-y)/80);
        if(edge<=0)continue;
        ctx.globalAlpha=edge*Math.sin(f*Math.PI)*.88;
        ctx.fillStyle=p.r>2?'#89e6ff':'#368dff';
        ctx.fillRect(x,y,p.r*1.45,p.r*1.45);
      }
      ctx.globalAlpha=1;
    }
    function tick(now) {
      if (!visible || document.hidden || !active) { request=0;return; }
      request=requestAnimationFrame(tick);
      if (last && now-last<1000/42) return;
      time+=last?Math.min(.1,(now-last)/1000):0;
      last=now;
      px+=(aim.x-px)*.15;py+=(aim.y-py)*.15;power+=(aim.force-power)*.14;
      paint(time);
    }
    updatePortrait=()=>{
      cancelAnimationFrame(request);
      last=0;
      if (!active) {
        time=Math.max(2.4,time);
        power=aim.force=0;pulse=-9;
        paint(time);
      } else if(visible && !document.hidden) request=requestAnimationFrame(tick);
    };
    paint(time);
    image.hidden=true;
    canvas.hidden=false;
    new IntersectionObserver(([entry])=>{
      visible=entry.isIntersecting;
      updatePortrait();
    }).observe(portrait);
    document.addEventListener('visibilitychange',updatePortrait);
  }
  if(image.complete) setup();
  else image.addEventListener('load',setup,{once:true});
})();
