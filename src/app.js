window.onerror=(message,file,line)=>window.webkit.messageHandlers.host.postMessage({op:"result",value:message+" at "+line})
const $ = id => document.getElementById(id)
const post = (op, data={}) => window.webkit.messageHandlers.host.postMessage({op,...data})
const term = new Terminal({allowProposedApi:true,fontFamily:'Menlo, monospace',fontSize:14,lineHeight:1.22,
  cursorBlink:true,scrollback:10000,theme:{background:'#10141c',foreground:'#e0e6f1',cursor:'#66dfbf'}})
const fit = new FitAddon.FitAddon()
term.loadAddon(fit)
term.open($('terminal'))
const editor=$('editor'), code=$('code')
let nonce, pid=0, pending=false, buffer='', timeout
function ready(id=0) {
  pid=id
  $('edit').disabled=!id
  $('state').textContent=id?'Python · 就绪':'输入 python3 并回车即可使用编辑器'
}
function connected(token,test,demo) {
  nonce=token
  ready()
  term.onResize(({rows,cols})=>post('resize',{rows,cols}))
  new ResizeObserver(()=>fit.fit()).observe($('terminal'))
  fit.fit()
  post('resize',{rows:term.rows,cols:term.cols})
  term.focus()
  if(test) selfTest()
  else if(demo) runDemo()
}
term.parser.registerOscHandler(777, data=>{
  const [token,id]=data.split(':')
  if(token===nonce) ready(Number(id))
  return true
})
function input(value) {
  if(pending) return
  ready()
  post('input',{value})
}
term.onData(input)
function display(raw) { term.write(Uint8Array.from(raw,c=>c.charCodeAt(0))) }
function output(data) {
  const raw=atob(data)
  if(!pending) return display(raw)
  // Drop readline's private dispatch echo only after Python acknowledges it.
  buffer+=raw
  const ack='\x1b]778;'+nonce+'\x07'
  const pos=buffer.indexOf(ack)
  if(pos>=0) {
    clearTimeout(timeout)
    pending=false
    post('remember',{value:code.value})
    draft=null
    code.value=''
    display(buffer.slice(pos+ack.length))
    buffer=''
  }
}
function ended(){ready();$('state').textContent='会话已结束';term.writeln('\r\n[进程已退出]')}
function closeEditor(){editor.close();term.focus()}
$('cancel').onclick=closeEditor
editor.onclose=()=>term.focus()
const list=$('historyList'), clearButton=$('clearHistory')
let entries=[], draft=null, clearTimer
function resetClear(){
  clearTimeout(clearTimer)
  clearButton.textContent='清空历史'
}
function showHistory(data){
  entries=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(data),c=>c.charCodeAt(0))))
  list.replaceChildren(new Option(entries.length?'选择代码载入 · 不会自动执行':'暂无历史输入',''))
  entries.forEach(({source,date},i)=>{
    const first=source.trim().split('\n')[0]
    const label=new Date(date).toLocaleString('zh-CN',{hour12:false})
    list.add(new Option(label+' · '+source.split('\n').length+' 行 · '+first.slice(0,48),String(i)))
  })
  list.disabled=clearButton.disabled=!entries.length
  resetClear()
}
function historyError(){
  list.replaceChildren(new Option('无法读写本地历史'))
  list.disabled=true
  clearButton.disabled=false
}
list.onchange=()=>{
  if(!list.value)return
  if(draft===null)draft=code.value
  code.value=entries[Number(list.value)].source
  list.selectedIndex=0
  $('restore').hidden=false
  resetClear()
  code.focus()
}
$('restore').onclick=()=>{
  code.value=draft
  draft=null
  $('restore').hidden=true
  code.focus()
}
clearButton.onclick=()=>{
  if(clearButton.textContent==='确认清空'){
    resetClear()
    post('clearHistory')
  }else{
    clearButton.textContent='确认清空'
    clearTimer=setTimeout(resetClear,3500)
  }
}
$('edit').onclick=()=>{
  resetClear()
  $('restore').hidden=draft===null
  post('readHistory')
  editor.showModal()
  code.focus()
}
$('done').onclick=()=>{
  if(!pid || !code.value.trim()) return
  closeEditor()
  pending=true
  post('run',{pid,value:code.value})
  ready()
  timeout=setTimeout(()=>failed('未收到 Python 响应，草稿已保留'),4000)
}
function failed(message){
  clearTimeout(timeout)
  pending=false
  display(buffer)
  buffer=''
  $('state').textContent=message
}
document.addEventListener('keydown',e=>{
  if(e.metaKey && e.key==='e' && !editor.open){e.preventDefault();$('edit').click()}
  if(e.metaKey && e.key==='Enter' && editor.open){e.preventDefault();$('done').click()}
},true)
code.onkeydown=e=>{
  if(e.metaKey || e.isComposing || !['Tab','Enter'].includes(e.key))return
  e.preventDefault()
  const line=code.value.slice(0,code.selectionStart).split('\n').pop()
  const indent=line.match(/^[ \t]*/)[0]
  const extra=/[:([{]\s*(#.*)?$/.test(line)?'    ':''
  document.execCommand('insertText',false,e.key==='Tab'?'    ':'\n'+indent+extra)
}
async function selfTest(){
  const sleep=()=>new Promise(r=>setTimeout(r,100))
  const screen=()=>Array.from({length:term.buffer.active.length},(_,i)=>term.buffer.active.getLine(i).translateToString(true)).join('\n')
  async function wait(fn){for(let i=0;i<120;i++){if(fn())return;await sleep()}throw Error(screen())}
  try{
    await sleep()
    input("printf 'shell-%s\\n' ok\r")
    await wait(()=>screen().includes('shell-ok'))
    if(pid)throw Error('shell state')
    const hasLine=value=>screen().split('\n').some(line=>line.trimEnd()===value)
    input('sgf "$AWESOME_SGF_EXAMPLE"\r')
    await wait(()=>boards.size===1)
    await sleep()
    const initial=[...boards][0].marker.line
    input('sgf --pop\r')
    await wait(()=>!boards.size && $('state').textContent.includes('已移除'))
    await sleep()
    if(term.buffer.active.baseY+term.buffer.active.cursorY!==initial+1 ||
       term.buffer.active.length!==term.rows || !hasLine('shell-ok'))throw Error('short history')
    input('awesome-probe\r')
    await wait(()=>hasLine('scripts-ok'))
    input('mkdir -p "$AWESOME_DIR/log/a" "$AWESOME_DIR/log/b" "$AWESOME_DIR/log/c"\r')
    input('folders --clear\r')
    input('touch "$AWESOME_DIR/log/a/sample"\r')
    input('echo sample > "$AWESOME_DIR/log/b/output"\r')
    input('cat "$AWESOME_DIR/log/a/sample"\r')
    input('folders 1 "$AWESOME_DIR/log" | grep -q "/log/b$" && echo dir-order-ok\r')
    await wait(()=>hasLine('dir-order-ok'))
    input('touch "$AWESOME_DIR/log/a/sample"\r')
    input('folders 2 "$AWESOME_DIR/log" | sed "s|.*/||" | paste -sd, -\r')
    await wait(()=>hasLine('a,b'))
    input('if (( $+commands[yt-dlp] )); then printf sample > "$AWESOME_DIR/demo.mp4" && yt-dlp --ignore-config --no-update --enable-file-urls -P "$AWESOME_DIR/yt-test" "file://$AWESOME_DIR/demo.mp4" && folders 1 | grep -q "/yt-test$" && echo dl-tracked; else echo dl-unavailable; fi\r')
    await wait(()=>hasLine('dl-tracked') || hasLine('dl-unavailable'))
    post('geometry',{value:hasLine('dl-tracked')?'yt-dlp verified':'yt-dlp unavailable'})
    input('help | grep -q "awesome-probe" && help recent | grep -q -- "--scan" && echo help-works\r')
    await wait(()=>hasLine('help-works'))
    input('recent --scan "$AWESOME_SCRIPTS" | grep -q "/awesome-probe$" && echo recent-works\r')
    await wait(()=>hasLine('recent-works'))
    input('touch "$AWESOME_DIR/check.SgF" && recent 1 .sgf --scan "$AWESOME_DIR" | grep -q "/check.SgF$" && echo suffix-works\r')
    await wait(()=>hasLine('suffix-works'))
    input("PS1='demo $ '; RPS1=''; printf '\\033[2J\\033[H'\r")
    await sleep()
    input('echo GAME-REVIEW\r')
    await wait(()=>hasLine('GAME-REVIEW'))
    input('sgf "$AWESOME_SGF_EXAMPLE"\r')
    await wait(()=>boards.size===1 && ![...boards][0].viewer.hidden)
    const first=[...boards][0], viewer=first.viewer, find=name=>viewer.querySelector('.'+name)
    const canvas=find('goban'),jump=find('jump')
    const check=(condition,msg)=>{if(!condition)throw Error(msg)}
    await wait(()=>canvas.width>0 && term.element.contains(document.activeElement))
    const line=n=>term.buffer.active.getLine(n)?.translateToString(true).trimEnd()
    const anchor=()=>first.marker.line
    await wait(()=>line(anchor()+first.rows)?.includes('demo $'))
    check(line(anchor()-1).includes('sgf ') && line(anchor()-2)==='GAME-REVIEW','context')
    check(first.move===0 && find('prev').disabled,'start')
    find('next').click()
    canvas.click()
    viewer.dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight'}))
    check(first.move===2 && first.game.frames[first.move][0][0]==='w','before capture')
    find('next').click()
    check(first.move===3 && first.game.frames[first.move][0][0]==='.' && first.game.frames[first.move][1]===9,'capture')
    const pixels=canvas.getContext('2d').getImageData(0,0,canvas.width,canvas.height).data
    check(pixels.some((v,i)=>i%4===0 && v>220 && pixels[i+1]<140),'ring')
    find('prev').click()
    check(first.move===2,'back')
    jump.focus()
    jump.value='99'
    find('go').requestSubmit()
    check(first.move===2 && jump.hasAttribute('aria-invalid'),'range')
    jump.value='11'
    find('go').requestSubmit()
    check(first.move===11 && find('count').textContent==='11 / 13 手','jump')
    check(term.element.contains(document.activeElement),'focus')
    input('echo STILL-IN-SHELL\r')
    await wait(()=>hasLine('STILL-IN-SHELL'))
    await sleep()
    check(line(anchor()+first.rows).includes('echo STILL-IN-SHELL'),'prompt after board')
    check(!viewer.hidden && viewer.getBoundingClientRect().bottom<=surface.getBoundingClientRect().bottom,'inline')
    post('boardSnapshot')
    await sleep()
    input('printf "(;SZ[19];B[pd];W[dd])" > "$AWESOME_DIR/测试 19.sgf" && sgf "$AWESOME_DIR/测试 19.sgf"\r')
    await wait(()=>boards.size===2)
    const second=[...boards][1]
    second.viewer.querySelector('.goban').click()
    second.viewer.dispatchEvent(new KeyboardEvent('keydown',{key:'End'}))
    check(second.move===2 && second.game.frames[2][1]===60 && first.move===11,'independent')
    second.viewer.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape'}))
    input('for i in {1..45}; do echo row-$i; done\r')
    await wait(()=>hasLine('row-45') && viewer.hidden && second.viewer.hidden)
    term.scrollToLine(anchor()-1)
    await wait(()=>!viewer.hidden)
    const top=viewer.getBoundingClientRect().top
    viewer.dispatchEvent(new WheelEvent('wheel',{deltaY:54,bubbles:true}))
    await sleep()
    check(viewer.getBoundingClientRect().top<top-30,'scroll alignment')
    term.scrollToLine(anchor()-1)
    await sleep()
    find('next').click()
    check(first.move===12 && second.move===2,'history controls')
    const width=$('terminal').style.width
    $('terminal').style.width='530px'
    await sleep()
    term.scrollToLine(anchor()-1)
    await sleep()
    check(viewer.clientWidth<530 && viewer.clientWidth>400 && line(anchor()-1).includes('sgf '),'reflow')
    $('terminal').style.width=width
    await sleep()
    find('leave').click()
    await wait(()=>term.buffer.active.viewportY===term.buffer.active.baseY)
    const pop=async count=>{
      const before=term.buffer.active.baseY+term.buffer.active.cursorY
      input('sgf --pop\r')
      await wait(()=>boards.size===count && $('state').textContent.includes('已移除'))
      await sleep()
      check(!$('state').textContent.includes('保留原行'),'compact fallback')
      return before+1-term.buffer.active.baseY-term.buffer.active.cursorY
    }
    check(await pop(1)===second.rows,'reclaim newest')
    check(boards.has(first) && first.move===12 && !second.viewer.isConnected,'LIFO')
    term.scrollToLine(anchor()-1)
    await wait(()=>!viewer.hidden)
    find('prev').click()
    check(first.move===11,'remaining board state')
    find('leave').click()
    await sleep()
    check(await pop(0)===first.rows,'reclaim oldest')
    check(hasLine('row-45') && hasLine('STILL-IN-SHELL') && hasLine('GAME-REVIEW'),'preserve output')
    input('sgf --pop\r')
    await wait(()=>$('state').textContent.includes('没有可移除'))
    async function resize(w,h){
      post('testSize',{w,h})
      await wait(()=>innerHeight===h && innerWidth===w)
      await sleep()
    }
    function checkCursor(label){
      const box=surface.getBoundingClientRect(), buf=term.buffer.active
      const bottom=box.top+(buf.baseY+buf.cursorY-buf.viewportY+1)*box.height/term.rows
      const gap=innerHeight-bottom
      post('geometry',{value:label+' '+innerWidth+'x'+innerHeight+' rows='+term.rows+' gap='+gap+' surfaceGap='+(innerHeight-box.bottom)})
      check(buf.viewportY===buf.baseY,'not at bottom')
      check(gap>=23.5 && box.bottom<=innerHeight-23.5 && box.right<=innerWidth, 'clipped terminal')
      const cursor=surface.querySelector('.xterm-cursor')
      if(cursor)check(cursor.getBoundingClientRect().bottom<=innerHeight-23,'clipped cursor')
    }
    await resize(980,672)
    const longName='Go-Collection-'+'Round-'.repeat(14)+'Final.sgf'
    input('cp "$AWESOME_DIR/测试 19.sgf" "$AWESOME_DIR/'+longName+'"\r')
    await sleep()
    input('sgf "$AWESOME_DIR/'+longName+'"\r')
    await wait(()=>boards.size===1)
    const fresh=[...boards][0]
    await wait(()=>line(fresh.marker.line+fresh.rows)?.includes('demo $'))
    fresh.viewer.querySelector('.next').click()
    await sleep()
    checkCursor('wrapped')
    term.options.cursorBlink=false
    await sleep()
    post('boardSnapshot',{value:'cursor'})
    await sleep()
    term.options.cursorBlink=true
    for(const [w,h] of [[980,662],[740,490],[980,672]]){
      await resize(w,h)
      checkCursor('resize')
    }
    input('echo VISIBLE-PROMPT\r')
    await wait(()=>hasLine('VISIBLE-PROMPT'))
    checkCursor('input')
    term.scrollLines(-6)
    await wait(()=>term.buffer.active.viewportY<term.buffer.active.baseY)
    fresh.viewer.querySelector('.leave').click()
    await wait(()=>term.buffer.active.viewportY===term.buffer.active.baseY)
    check(await pop(0)===fresh.rows,'visible removal')
    checkCursor('after pop')
    input("printf '%s\\n' 'one 你好 (x)' 'two * [xx]'\r")
    await wait(()=>hasLine('two * [xx]'))
    input("printf '<%s>\\n' $2 \"$1\"\r")
    await wait(()=>hasLine('<one 你好 (x)>') && hasLine('<two * [xx]>'))
    input("printf 'next:%s\\n' $1\r")
    await wait(()=>hasLine('next:<two * [xx]>'))
    input("ref_fn() { printf 'fn:%s\\n' \"$1\"; }\r")
    await sleep()
    input('ref_fn $1\r')
    await wait(()=>hasLine('fn:next:<two * [xx]>'))
    input("zsh -fc 'print -r -- script:$1' demo data\r")
    await wait(()=>hasLine('script:data'))
    input("printf 'alpha\\n\\nthird\\n'\r")
    await wait(()=>hasLine('third'))
    input("printf 'B=<%s> C=<%s>\\n' $2 $3\r")
    await wait(()=>hasLine('B=<> C=<third>'))
    input("mkdir \"$AWESOME_DIR/refs\" && cp \"$AWESOME_SGF_EXAMPLE\" \"$AWESOME_DIR/refs/second.SGF\" && sleep 0.1 && cp \"$AWESOME_DIR/测试 19.sgf\" \"$AWESOME_DIR/refs/\"'中文 (a) \"quotes\" $(printf NEVER) ; * "+'x'.repeat(116)+".sgf' && echo prepared\r")
    await wait(()=>hasLine('prepared'))
    input('recent 2 sgf --scan "$AWESOME_DIR/refs"\r')
    await wait(()=>screen().includes('/refs/second.SGF'))
    input('true\r')
    await sleep()
    input('sgf $1\r')
    await wait(()=>boards.size===1)
    const refBoard=[...boards][0]
    check(refBoard.game.size===19 && refBoard.game.name.includes('$(printf NEVER)'),'literal long path')
    input('sgf $2\r')
    await wait(()=>boards.size===2)
    check([...boards][1].game.size===9 && [...boards][1].game.name==='second.SGF','second reference')
    await pop(1)
    await pop(0)
    input("printf 'literal:%s\\n' '$1'\r")
    await wait(()=>hasLine('literal:$1'))
    input("printf 'no newline'\r")
    await sleep()
    input("printf 'no-lf:<%s>\\n' $1\r")
    await wait(()=>hasLine('no-lf:<no newline>'))
    input('2**16\r')
    await wait(()=>hasLine('65536'))
    input('\x1b[A\x7f5\r')
    await wait(()=>hasLine('32768'))
    input('  ((12 + 3) * 7 - 5) / 4  \r')
    await wait(()=>hasLine('25.0'))
    input('107 % 10 + 96 // 3\r')
    await wait(()=>hasLine('39'))
    input('1/0\r')
    await wait(()=>screen().includes('division by zero'))
    input('echo "2**16" | cat\r')
    await wait(()=>hasLine('2**16'))
    input('awesome_missing_command_42\r')
    await wait(()=>screen().includes('command not found: awesome_missing_command_42'))
    if(pid)throw Error('unexpected Python state')
    input('python3\r')
    await wait(()=>pid)
    input('seed=81\r')
    await wait(()=>pid)
    $('edit').click()
    code.value='for i in range(2):'
    code.setSelectionRange(code.value.length,code.value.length)
    code.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter'}))
    if(!code.value.endsWith('\n    '))throw Error('indent')
    code.value+='answer=math.sqrt(seed)+i\nanswer'
    $('done').click()
    if(editor.open)throw Error('dialog')
    await wait(()=>pid && screen().includes('10.0'))
    input('print(answer+100)\r')
    await wait(()=>pid && screen().includes('110.0'))
    $('edit').click()
    await wait(()=>entries.length===1)
    code.value='临时草稿'
    list.selectedIndex=1
    list.dispatchEvent(new Event('change'))
    if(code.value!=='for i in range(2):\n    answer=math.sqrt(seed)+i\nanswer' || !pid || !editor.open)throw Error('history load')
    $('restore').click()
    if(code.value!=='临时草稿')throw Error('restore')
    code.value='reply=input("中文测试> ")'
    $('done').click()
    await wait(()=>!pending && screen().includes('中文测试> '))
    if(pid || !term.element.contains(document.activeElement))throw Error('focus or input state')
    input('你好\r')
    await wait(()=>pid)
    $('edit').click()
    code.value='print(reply+"!")\n1/0'
    $('done').click()
    await wait(()=>pid && screen().includes('你好!') && screen().includes('ZeroDivisionError'))
    await wait(()=>entries.length===3)
    entries=[]
    $('edit').click()
    await wait(()=>entries.length===3)
    if(!entries[0].source.includes('1/0') || !entries[1].source.includes('中文测试'))throw Error('history order')
    clearButton.click()
    clearButton.click()
    await wait(()=>list.disabled && entries.length===0)
    $('cancel').click()
    input('while True:\r')
    await sleep()
    if(pid)throw Error('continuation')
    input('    pass\r\r')
    await sleep()
    input('\x03')
    await wait(()=>pid && screen().includes('KeyboardInterrupt'))
    input('exit()\r')
    await sleep();await sleep()
    const s=screen()
    if(pid || !s.includes('>>> import math') || !s.includes('...     answer=') || s.includes('ps1.run'))throw Error(s)
    post('result',{value:'PASS'})
  }catch(e){post('result',{value:String(e)})}
}
post('start')

async function runDemo(){
  const tick=()=>new Promise(done=>setTimeout(done,100))
  input('sgf "$AWESOME_SGF_EXAMPLE"\r')
  for(let i=0;i<100;i++){
    await tick()
    if(!boards.size || term.buffer.active.cursorX===0)continue
    const board=[...boards][0]
    for(let n=0;n<3;n++)board.viewer.querySelector('.next').click()
    term.options.cursorBlink=false
    await tick()
    post('boardSnapshot')
    await tick()
    term.options.cursorBlink=true
    return
  }
}
