const {chromium}=require('playwright');
(async()=>{const b=await chromium.launch();const p=await b.newPage({viewport:{width:1704,height:892},deviceScaleFactor:2});
await p.goto('file://'+__dirname+'/merged2.html');await p.evaluate(()=>document.fonts.ready);await p.waitForTimeout(800);
await p.screenshot({path:__dirname+'/merged2.png',fullPage:true});await b.close()})();
