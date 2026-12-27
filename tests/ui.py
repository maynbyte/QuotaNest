"""Run from the project root with python3 tests/ui.py. Requires Playwright + Chromium."""
from playwright.sync_api import sync_playwright
from pathlib import Path
import os
with sync_playwright() as pw:
    browser=pw.chromium.launch(executable_path=os.environ.get("CHROME","/usr/bin/chromium"),args=['--no-sandbox'])
    page=browser.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True,has_touch=True,timezone_id="Asia/Manila")
    errors=[]
    page.on("pageerror",lambda e:errors.append(str(e)))
    page.add_init_script("""window.Native={
      load:()=>localStorage.snap||'',
      save:s=>{localStorage.snap=s;return true},
      connect:(id,p)=>window.awaiting=id,
      connectFeed:(id,url,tok)=>{window.awaiting=id;window.lastFeed={url,tok};},
      acceptFeed:(id,tok)=>true,
      syncFeed:(id,url,tok)=>{window.awaiting=id;window.lastSync={url,tok};},
      readClipboard:()=>window.mockClip||'',
      limits:()=>{},accept:()=>true,sync:id=>window.awaiting=id,forget:()=>{},open:()=>{}
    }""")
    page.set_default_timeout(3500)
    page.goto((Path('assets/index.html').absolute()).as_uri())
    def shot(name):
        if os.getenv("SHOTS"):
            page.screenshot(path=os.path.join(os.environ['SHOTS'],name+'.png'))
    def click(a,v=None):
        page.locator('[data-do="'+a+'"]'+('' if v is None else '[data-v="'+v+'"]')).first.click()
    def val(s):
        return page.evaluate(s)
    def widths():
        for width in [320,360,412,600,390]:
            page.set_viewport_size({'width':width,'height':844})
            assert val('document.body.scrollWidth<=innerWidth'), (width,val('screen'))
    assert not errors,errors
    widths()
    shot('welcome')
    click("demo")
    widths()
    shot('overview')
    click('tab','clock')
    shot('schedule')
    click('detail')
    shot('detail')
    click('back')
    click('exit')
    assert val('state.rows.length')==0
    click('manual','codex')
    widths()
    page.fill('#label','Weekly')
    page.fill('#used','74% left')
    page.select_option('#cycle','weekly')
    click('saveManual')
    assert val('db.rows[0].used')==26
    page.reload()
    assert val('db.rows[0].used')==26
    click('detail')
    click('log')
    page.select_option('#mode','add')
    page.fill('#used','99')
    click('saveLog')
    assert val('db.rows[0].used')==26
    page.fill('#used','14')
    click('saveLog')
    assert val('db.rows[0].used')==40
    click('edit')
    page.select_option('#unit','tokens')
    page.fill('#used','1234')
    page.fill('#limit','1300')
    click('saveManual')
    assert val('db.rows[0].used')==1234
    click('back')
    click('add')
    click('group','api')
    click('api','openai')
    page.fill('#limit','10000')
    click('key')
    val("""received(window.awaiting,JSON.stringify({month:new Date().toISOString().slice(0,7)+'-01',data:[{results:[{input_tokens:1200,output_tokens:300,num_model_requests:10}]}]}),'')""")
    assert val('db.rows[1].used')==1500
    click('refresh')
    val("""received(window.awaiting,null,'Offline')""")
    assert val('db.rows[1].used')==1500 and val('db.rows[1].error')=='Offline'
    page.locator('button.card').last.click()
    click('rates')
    val("""rateResult(focusId,'',JSON.stringify({data:[{id:'proj_abc',name:'Work'}]}),'')""")
    click('project')
    val("""rateResult(focusId,'proj_abc',JSON.stringify({data:[{model:'Example',tpm:10000,rpm:60}]}),'')""")
    assert '10,000' in page.locator('#app').inner_text()
    click('back')
    click('remove')
    click('delete')
    assert val('db.rows.length')==1
    val("state.rows[0].next=Date.now()-1;tick()")
    assert val('db.rows[0].used')==0
    # Smart Share / Import flow: updates existing Codex Weekly + creates new Codex 5-hour limit
    val("""onSharedText('Codex /status\\n5h limit: 64% left (resets in 2h 15m)\\nWeekly: 82% left (resets in 3d)')""")
    widths()
    assert val('importState.entries.length')==2
    click('applyImport')
    assert val('db.rows.length')==2
    assert val("db.rows.find(r=>r.label==='Weekly').used")==18
    assert val("db.rows.find(r=>r.label==='5-hour limit').used")==36
    # Clipboard Smart Paste flow
    click('smartImport')
    val("window.mockClip='Cursor Pro Plan\\n$12.50 / $20.00 included usage\\nResets in 5 days'")
    click('pasteClip')
    assert val('importState.entries.length')==1
    click('applyImport')
    assert val("db.rows.find(r=>r.p==='cursor').used")==12.5
    click('back')
    # Auto-sync URL subscription flow
    click('add')
    click('manual','claude')
    click('subMode','feed')
    widths()
    page.fill('#label','Session')
    page.fill('#feedUrl','https://quota.example.com/claude.json')
    page.fill('#feedKey','claude-5h')
    page.select_option('#feedAuth','bearer')
    click('connectFeed')
    assert val('window.lastFeed.url')=='https://quota.example.com/claude.json' and val('window.lastFeed.tok') is True
    val("""received(window.awaiting,JSON.stringify({trackers:[{key:'claude-5h',remaining_percent:70,cycle:'five',reset_in_seconds:3600,details:{Plan:'Max'}}]}),'')""")
    assert val("db.rows.find(r=>r.p==='claude').used")==30
    assert val("db.rows.find(r=>r.p==='claude').live") is True
    # Trigger live refresh of auto-sync subscription
    page.locator('button.card',has_text='Claude').first.click()
    click('sync')
    assert val('window.lastSync.url')=='https://quota.example.com/claude.json'
    val("""received(window.awaiting,JSON.stringify({trackers:[{key:'claude-5h',remaining_percent:55,cycle:'five',reset_in_seconds:3000}]}),'')""")
    assert val("db.rows.find(r=>r.p==='claude').used")==45
    click('back')
    # XSS safety check
    click('add')
    click('manual','custom')
    page.fill('#label','<img src=x onerror="throw 1">')
    click('saveManual')
    assert not page.locator('img').count()
    assert not errors,errors
    print('UI checks passed')
    browser.close()
