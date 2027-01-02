const{chromium}=require('playwright'),fs=require('fs');const[part,night,q,x,y,w,h,out,bg='1']=process.argv.slice(2);
(async()=>{const b=await chromium.launch(),p=await b.newPage();p.on('pageerror',e=>console.log('ERR',e.message,e.stack.slice(0,500)));p.on('console',m=>console.log(m.text()));await p.setContent('<canvas></canvas>');
for(const f of['tools','scene','room','figures'])if(fs.existsSync(__dirname+`/${f}.js`))await p.addScriptTag({path:__dirname+`/${f}.js`});
const d=await p.evaluate(([part,night,q,box,bg])=>{const S=scene(part,night,q,box);if(bg){S.X.fillStyle=S.PAPER;S.X.fillRect(0,0,1e5,1e5)}PARTS[part](S);return S.C.toDataURL()},[part,+night,+q,[+x,+y,+w,+h],+bg]);fs.writeFileSync(out,Buffer.from(d.split(',')[1],'base64'));await b.close()})()
