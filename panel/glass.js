const repeat=(n,f)=>Array.from({length:n},(_,i)=>f(i)).join('')
function seed(n){return ()=>((n=Math.imul(n,1664525)+1013904223>>>0)/4294967296)}
const paths={stop:'M6 6h12v12H6z',start:'M6 4v16l14-8z',terminal:'m4 6 6 6-6 6m8 0h9',cube:'M12 2 2 7.5v10L12 23l10-5.5v-10L12 2Zm0 21V13L2 7.5M12 13l10-5.5M7 5l10 5.5',reset:'M4 11a8.3 8.3 0 1 1 1.3 6M4 5v6h6',plus:'M4 12h16M12 4v16',cross:'M5 5l14 14M19 5 5 19'}
function icon(k){return `<svg class="ico" viewBox="0 0 24 24" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" fill="${['start','stop'].includes(k)?'currentColor':'none'}"><path d="${paths[k]}"/></svg>`}
const logo=`<svg viewBox="0 0 32 42" fill="currentColor"><path d="M7 1h18v5H7zM9 8h14v10l8 16q2 6-5 6H6q-7 0-5-6l8-16Zm5 0v11l-4 8q4-3 12 0l-4-8V8Z" fill-rule="evenodd"/></svg>`
function jar(p,i,detail=2){
const active=p.sampled && p.state==="Running"
let id='g'+i, g=n=>'url(#'+id+n+')'
const grad=(n,colors,vert=false)=>`<linearGradient id="${id+n}" ${vert?'x2="0" y2="1"':''}>${colors.split(' ').map((v,j,a)=>`<stop offset="${j/(a.length-1)}" stop-color="#${v.slice(0,6)}" stop-opacity="${v.slice(6)||1}"/>`).join('')}</linearGradient>`
return `<span class="glass ${active?'full':''}"><svg viewBox="0 0 94 170" aria-hidden="true"><defs>
${grad(0,'514548 f3e7e4 97878a ebdcd9 bcb0b3 786c72 5d5157 9d8a8b 504449 302b31 a69090')}
${grad(1,'efe6eb.7 cbb9c1.3 ffffff.09 ffffff.21 ffffff.03 130b11.32 372a31.5 ffffff.38 ffffff.12')}
${grad(4,'ffffff.76 ffffff.08 ffffff.01 ffffff.5',true)}
</defs>
<ellipse cx="47" cy="159" rx="37" ry="5" fill="#080407" opacity=".6"/>
<path d="M23 21v9q0 3-6 7-5 3-5 10v100q0 12 11 13 24 3 48 0 11-1 11-13V47q0-7-5-10-6-4-6-7v-9Z" fill="${g(1)}" stroke="${g(4)}" stroke-width="1.9"/>
<ellipse cx="47" cy="44" rx="33" ry="6" fill="none" stroke="#ffffff27"/></svg>
${p.name?`<canvas data-blood="${escapeText(p.name)}" width="${58*detail}" height="${115*detail}"></canvas>`:''}
<svg viewBox="0 0 94 170" aria-hidden="true">
<path d="M17 48v91m4-96 4-5" stroke="#fff" stroke-width="2.2" stroke-linecap="round" opacity=".72"/><rect x="23" y="47" width="6" height="96" rx="3" fill="${g(4)}" opacity=".48"/>
<path d="M78 52v86m-5-96-5-5" stroke="white" stroke-width="1.7" opacity=".54"/><path d="M16 148q1 9 15 9h31q13 0 16-9" stroke="${active?'#ff6165':'#ede2ec'}" stroke-width="2" fill="none" opacity=".72"/>
${repeat(11,j=>`<path d="M68 ${57+j*8}h-${j%5?6:13}" stroke="#fffb" stroke-width="1.4"/>`)}
<rect x="23" y="22" width="48" height="10" rx="3" fill="${g(0)}" opacity=".65"/><rect x="18" y="5" width="58" height="21" rx="4" fill="${g(0)}"/>
${repeat(28,j=>`<path d="M${20+2*j} 8v14" stroke="#180b11" stroke-opacity=".51" stroke-width=".88"/>`)}
<path d="M21 6h51" stroke="#fffb"/><path d="M20 24h54" stroke="#261c1d" stroke-width="2"/></svg></span>`
}
