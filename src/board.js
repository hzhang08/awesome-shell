const boards = new Set()
const layer=$('boards')
const surface=term.element.querySelector('.xterm-screen')
function layoutBoards(){
  if(!boards.size)return
  const box=surface.getBoundingClientRect()
  const row=box.height/term.rows
  Object.assign(layer.style,{left:box.left+'px',top:box.top+'px',width:box.width+'px',height:box.height+'px'})
  const buf=term.buffer.active
  for(const b of boards){
    const start=b.marker.line
    const offset=start-buf.viewportY
    let visible=buf.type==='normal' && offset<term.rows && offset+b.rows>0
    // If an application rewrites these cells, never cover its text or cursor.
    if(visible){
      const cursor=buf.baseY+buf.cursorY
      if(cursor>=start && cursor<start+b.rows)visible=false
      for(let i=0;visible && i<b.rows;i++){
        if(buf.getLine(start+i)?.translateToString(true))visible=false
      }
    }
    if(!visible && b.viewer.contains(document.activeElement))term.focus()
    b.viewer.hidden=!visible
    if(visible){
      b.viewer.style.top=(offset*row+2)+'px'
      b.viewer.style.height=(b.rows*row-4)+'px'
    }
  }
}
term.onRender(layoutBoards)
term.onScroll(layoutBoards)
term.onResize(layoutBoards)
term.buffer.onBufferChange(layoutBoards)
term.onWriteParsed(layoutBoards)
let wheelDelta=0
layer.addEventListener('wheel',e=>{
  e.preventDefault()
  wheelDelta+=e.deltaY*(e.deltaMode===1?18:1)
  const rows=Math.trunc(wheelDelta/18)
  wheelDelta-=rows*18
  if(rows)term.scrollLines(rows)
},{passive:false})

// xterm 6 has no public deletion API for arbitrary scrollback. Only compact
// intact, empty reservations. On incompatible versions just discard the UI.
function collapseRows(board){
  const start=board.marker.line, count=board.rows, end=start+count
  const core=term._core, buf=core?.buffer, lines=buf?.lines
  if(start<0 || board.end?.line!==end || !lines?.splice || !lines.get ||
     !core._viewport?.queueSync || buf.ybase+buf.y<end ||
     lines.length!==buf.ybase+term.rows || end>=lines.length)return false
  for(let i=start;i<end;i++){
    const row=lines.get(i)
    if(!row || row.isWrapped || row.getTrimmedLength()!==0)return false
  }
  const shift=y=>y<start ? y : Math.max(start,y-count)
  const cursor=buf.ybase+buf.y, base=Math.max(0,buf.ybase-count)
  const display=buf.ydisp===buf.ybase ? base : Math.min(base,shift(buf.ydisp))
  const padding=[]
  for(let i=0;i<count-buf.ybase;i++)padding.push(lines.get(start+i).clone())
  term.clearSelection()
  // CircularList.splice notifies xterm's markers, disposing the removed board.
  lines.splice(start,count)
  for(const blank of padding)lines.push(blank)
  buf.savedY=shift(buf.savedY)
  buf.ybase=base
  buf.ydisp=display
  buf.y=cursor-count-base
  core._viewport.queueSync()
  term.refresh(0,term.rows-1)
  return true
}
function popBoard(){
  const board=Array.from(boards).pop()
  if(!board){
    $('state').textContent='sgf · 当前终端没有可移除的棋盘'
    return
  }
  const compacted=collapseRows(board)
  if(!board.marker.isDisposed)board.marker.dispose()
  $('state').textContent='sgf · 已移除最近的棋盘，剩余 '+boards.size+' 张'+(compacted?'':'（保留原行）')
  layoutBoards()
}

term.parser.registerOscHandler(779,data=>{
  const [token,payload]=data.split(':')
  if(token!==nonce || term.buffer.active.type!=='normal')return true
  if(payload==='pop'){popBoard();return true}
  try{
    const game=JSON.parse(atob(payload))
    if(!Number.isInteger(game.rows)||game.rows<17||game.rows>29||
       !Number.isInteger(game.size)||game.size<2||game.size>25||
       !Array.isArray(game.frames)||!game.frames.length||game.frames.length>4097||
       !game.frames.every(f=>typeof f[0]==='string' && f[0].length===game.size**2))return true
    const marker=term.registerMarker(-game.rows)
    if(marker)mountBoard(game,marker)
  }catch(e){console.error(e)}
  return true
})

function mountBoard(game,marker){
  const viewer=document.getElementById('boardTemplate').content.firstElementChild.cloneNode(true)
  const $=name=>viewer.querySelector('.'+name)
  const canvas=$('goban'), jump=$('jump')
  let move=0
  const board={viewer,marker,end:term.registerMarker(),rows:game.rows,game,get move(){return move}}
  boards.add(board)
  layer.append(viewer)
  $('fileName').textContent=game.name
  const observer=new ResizeObserver(drawBoard)
  observer.observe($('stage'))
  marker.onDispose(()=>{
    if(viewer.contains(document.activeElement))term.focus()
    board.end?.dispose()
    observer.disconnect()
    boards.delete(board)
    viewer.remove()
  })
  seek(0)
  layoutBoards()
  function seek(n){
    const end=game.frames.length-1
    move=Math.min(end,Math.max(0,n))
    $('count').textContent=move+' / '+end+' 手'
    $('prev').disabled=move===0
    $('next').disabled=move===end
    jump.value=String(move)
    jump.removeAttribute('aria-invalid')
    const [,last,color]=game.frames[move]
    $('turn').textContent=!color?'初始局面':(color==='b'?'● 黑':'○ 白')+(last===null?' · 停一手':'')
    drawBoard()
  }
  function focusShell(){
    term.scrollToBottom()
    term.focus()
  }
  $('prev').onclick=()=>{seek(move-1);term.focus()}
  $('next').onclick=()=>{seek(move+1);term.focus()}
  $('leave').onclick=focusShell
  canvas.onclick=()=>viewer.focus({preventScroll:true})
  jump.onfocus=()=>jump.select()
  $('go').onsubmit=e=>{
    e.preventDefault()
    if(!/^\d+$/.test(jump.value.trim()) || +jump.value>=game.frames.length){
      jump.setAttribute('aria-invalid','true')
      jump.focus()
      jump.select()
      return
    }
    seek(+jump.value)
    term.focus()
  }
  viewer.onkeydown=e=>{
    if(e.key==='Escape'||e.key==='q'||(e.ctrlKey&&e.key==='c'))focusShell()
    else if(e.target===jump)return
    else if(e.key==='ArrowLeft')seek(move-1)
    else if(e.key==='ArrowRight')seek(move+1)
    else if(e.key==='Home')seek(0)
    else if(e.key==='End')seek(game.frames.length-1)
    else if(e.key==='g')jump.focus()
    else return
    e.preventDefault()
  }
  function drawBoard(){
    if(!game)return
    const size=game.size, [stones,last]=game.frames[move]
    const width=Math.floor(Math.min($('stage').clientWidth,$('stage').clientHeight))
    if(width<1)return
    canvas.width=canvas.height=Math.round(width*devicePixelRatio)
    canvas.style.width=canvas.style.height=width+'px'
    const ctx=canvas.getContext('2d')
    const step=canvas.width/(size+1)
    ctx.scale(step,step)
    ctx.translate(1,1)
    const wood=ctx.createLinearGradient(-1,-1,size,size)
    wood.addColorStop(0,'#f6d69a');wood.addColorStop(1,'#d69e57')
    ctx.fillStyle=wood
    ctx.fillRect(-1,-1,size+1,size+1)
    ctx.lineWidth=Math.max(1/step,.029)
    ctx.strokeStyle='#623d1c'
    ctx.fillStyle='#583311'
    ctx.textAlign='center'
    ctx.textBaseline='middle'
    ctx.font='0.39px Menlo'
    ctx.beginPath()
    for(let i=0;i<size;i++){
      ctx.moveTo(i,0);ctx.lineTo(i,size-1)
      ctx.moveTo(0,i);ctx.lineTo(size-1,i)
      if(width/(size+1)>=13){
        ctx.fillText('ABCDEFGHJKLMNOPQRSTUVWXYZ'[i],i,-.58)
        ctx.fillText(String(size-i),-.58,i)
      }
    }
    ctx.stroke()
    function circle(x,y,r){
      ctx.beginPath();ctx.arc(x,y,r,0,2*Math.PI)
    }
    if([9,13,19].includes(size)){
      const low=size===9?2:3, mid=(size-1)/2
      const marks=[low,mid,size-1-low]
      for(const x of marks)for(const y of marks){
        if(size!==19 && (x===mid)!==(y===mid))continue
        circle(x,y,.102);ctx.fill()
      }
    }
    for(let i=0;i<stones.length;i++){
      if(stones[i]==='.')continue
      const x=i%size,y=Math.floor(i/size),black=stones[i]==='b'
      const gloss=ctx.createRadialGradient(x-.17,y-.2,.02,x,y,.49)
      gloss.addColorStop(0,black?'#525560':'#ffffff')
      gloss.addColorStop(1,black?'#080b11':'#cbc8c1')
      circle(x+.025,y+.06,.48);ctx.fillStyle='#40250655';ctx.fill()
      circle(x,y,.477);ctx.fillStyle=gloss;ctx.fill()
      if(i===last){
        circle(x,y,.255)
        ctx.lineWidth=.095
        ctx.strokeStyle=black?'#ff7969':'#c92230'
        ctx.stroke()
      }
    }
  }
}
