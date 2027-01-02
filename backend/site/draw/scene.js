/* The mosque of the first screen in ink. Units as in the old film: floor line y=640, niche 700..900, pulpit 872..1070. */
const scene=(part,night,q,box)=>{
 const PAPER=night?'#0d0b0b':'#f5f4f2',INK=night?[235,230,220]:[23,21,20],RED=night?[176,48,66]:[168,28,52];
 const [X0,Y0,W,H]=box,C=document.createElement('canvas');C.width=Math.ceil(W*q);C.height=Math.ceil(H*q);const X=C.getContext('2d');
 const lay=(f,c=INK)=>{const s=new Sheet(W,H,q,X0,Y0);f(s);X.setTransform(1,0,0,1,0,0);X.drawImage(s.image(c),0,0)};
 const paper=(f,col=PAPER)=>{X.setTransform(q,0,0,q,-X0*q,-Y0*q);X.fillStyle=col;X.beginPath();f(X);X.fill()};
 const erase=f=>{X.globalCompositeOperation='destination-out';paper(f,'#000');X.globalCompositeOperation='source-over'};
 const r=random(4711),line=(a,b,c,d,w,e=w)=>[[a,b,w],[(a+c)/2+(r()-.5)*1.5,(b+d)/2+(r()-.5)*1.5,(w+e)/2],[c,d,e]];
 const poly=p=>x=>{p.forEach((c,i)=>i?x.lineTo(c[0],c[1]):x.moveTo(c[0],c[1]));x.closePath()};
 // a pointed arch: points from the left foot over the top to the right foot
 const arch=(cx,y,hw,h,n=14)=>{const o=[];for(let i=0;i<=n;i++){const t=i/n,a=t*1.25;o.push([cx-hw*(1-Math.pow(t,2.1)*1),y-h*Math.sin(t*Math.PI/2*.98)/Math.sin(Math.PI/2*.98)*(1-.0*a)])}return[...o,...o.slice(0,-1).reverse().map(p=>[2*cx-p[0],p[1]])]};
 const wd=(p,w)=>p.map(c=>[c[0],c[1],w]);
 return{C,X,q,X0,Y0,W,H,night,PAPER,INK,RED,lay,paper,erase,r,line,poly,arch,wd};
};
