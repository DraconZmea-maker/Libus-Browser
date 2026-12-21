const {chromium}=require('playwright-core');
const {pathToFileURL}=require('node:url');
(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true});
 try {
  const page=await browser.newPage();
  await page.goto(pathToFileURL(__dirname+'/editor.html').href);
  await page.waitForFunction(()=>document.body.dataset.test!==undefined);
  const state=await page.evaluate(()=>document.body.dataset.test);
  if(state!=='passed')throw Error(state);
 } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
