local source = arg[1] or 'src'
package.path = source .. '/?.lua;' .. package.path
package.preload['love.timer'] = function() return {} end
package.preload['love.filesystem'] = function() return {} end
package.loaded['lib.i18n'] = {set=function() end, L=function(s) return s end}
local messages = {}
love = {thread={getChannel=function(name)
  if name == 'out' then return {push=function(_,m) messages[#messages+1]=m end} end
  return {pop=function() return nil end}
end}}
local base = '/tmp/porthub-layout-cases-' .. os.time()
local function write(path, content)
  local f=assert(io.open(path,'wb')); f:write(content); f:close()
end
local function exists(path) local f=io.open(path,'rb'); if f then f:close(); return true end; return false end
local function run(command)
  local result=os.execute(command)
  return result==0 or result==true
end
local function test(name, prefix, mode, expected, multi, backup_fail)
  local dir=base..'/'..name
  assert(run('mkdir -p '..dir..'/input/'..prefix..'game '..dir..'/dest'))
  write(dir..'/input/'..prefix..'Game.sh', '#!/bin/sh\nGAMEDIR="/roms/ports/game"\nexit 0\n')
  write(dir..'/input/'..prefix..'game/data', 'fixture')
  if multi then
    assert(run('mkdir -p '..dir..'/input/other'))
    write(dir..'/input/other/Other.sh', '#!/bin/sh\n')
  end
  assert(run('cd '..dir..'/input && zip -qr '..dir..'/fixture.zip .'))
  local backup=base..'/backups'
  if backup_fail then backup=dir..'/notdir'; write(backup,'fixture') end
  messages={}
  assert(loadfile(source .. '/threads/install_thread.lua'))({
    name=name, slug=name, tmp_dir=base..'/work', ports_dir=dir..'/dest',
    local_file=dir..'/fixture.zip', mode=mode, margin=0, protected={}, knulli=true, script_backup_dir=backup,
    out_channel='out', in_channel='in', passwords={}
  })
  local last=messages[#messages]
  assert(last and (last.code or last.t)==expected, name..': '..tostring(last and (last.code or last.t)))
  if expected=='done' then
    local path=mode=='extract' and prefix..'Game.sh' or 'Game.sh'
    assert(exists(dir..'/dest/'..path), name..': script ausente')
    assert(exists(dir..'/dest/'..(mode=='extract' and prefix or '')..'game/data'))
    local f=assert(io.open(dir..'/dest/'..path,'rb'))
    local content=f:read('*a'); f:close()
    local expected_path=mode=='extract' and '/roms/ports/game' or dir..'/dest/game'
    assert(content=='#!/bin/sh\nGAMEDIR="'..expected_path..'"\nexit 0\n', name..': launcher alterado incorretamente')
  end
  print('PASS '..name)
end
test('root', '', 'port', 'done')
test('nested', 'wrapper/wrapper/', 'port', 'done')
test('roms', 'roms/ports/', 'port', 'done')
test('ambiguous', 'wrapper/', 'port', 'no_script', true)
test('extract', 'wrapper/wrapper/', 'extract', 'done')
test('backup_refused', '', 'port', 'no_write', false, true)
local patch = require('core.portpatch')
local original = [[#!/bin/bash
GAMEDIR="/roms/ports/strikers"
if [ -f "$GAMEDIR/libs.aarch64/libmali-bifrost-g31-rxp0-gbm.so" ]; then
  MALI_BLOB="$GAMEDIR/libs.aarch64/libmali-bifrost-g31-rxp0-gbm.so"
fi
]]
local patched=patch.apply(original,'/userdata/roms/ports','super-mario-strikers')
assert(patched:find('GAMEDIR="/userdata/roms/ports/strikers"',1,true))
assert(patched:find('MALI_BLOB="/usr/lib/libmali.so"',1,true))
assert(patch.apply(patched,'/userdata/roms/ports','super-mario-strikers')==patched)
assert(patch.apply('GAMEDIR="/userdata/roms/ports/game"','/userdata/roms/ports','game')=='GAMEDIR="/userdata/roms/ports/game"')
assert(patch.apply('GAMEDIR="/roms/ports2/game"','/userdata/roms/ports','game')=='GAMEDIR="/roms/ports2/game"')
local v7="NXV7_PORT='ducktales'\nfor root in /userdata/roms/ports /roms/ports; do :; done\n"
assert(patch.apply(v7,'/userdata/roms/ports','ducktales-remastered')==v7)
assert(patch.apply(original,'/userdata/roms/ports','other'):find('if [ -f "$GAMEDIR/libs.aarch64/libmali',1,true))
write('/tmp/strikers-patched.sh',patched)
assert(run('bash -n /tmp/strikers-patched.sh'))
print('PASS launcher Strikers, caminhos, idempotencia e bash -n')

-- Quem tentou instalar antes da correcao deve poder tentar novamente.
package.loaded.config={KNULLI=true}
package.loaded['lib.util']={safe_utf8=function(s)return s end,log=function()end}
package.loaded['core.prefs']={get=function()return '0' end}
love.filesystem={write=function()return true end}
local broken=require('core.broken')
local url='https://archive.org/download/silent-hill-4-the-room.-7z/super%20Mario%20strikers.rar'
local port={id='super-mario-strikers',name='Super Mario Strikers',download_url=url}
broken.data={items={[port.id]={code='no_script',url=url,size=888549548}},ok={}}
assert(broken.mark(port)==nil and broken.data.items[port.id]==nil)
broken.probe_list=function()end
assert(broken.on_install_error(port,'no_script','',{size=888549548}))
assert(broken.mark(port)~=nil, 'falha nova nao deve ser apagada pela migracao')
local other={id='outro',download_url=url}
broken.data={items={[other.id]={code='no_script',url=url}},ok={}}
assert(broken.mark(other)~=nil, 'outros pacotes devem continuar escondidos')
broken.data={items={},ok={}}
port.broken={reason='package',code='no_script',url=url,size=888549548,since='2026-11-25'}
assert(broken.mark(port)==nil and broken.data.ok[port.id].by=='installer')
print('PASS migracao das marcas antigas sem apagar falhas novas')

assert(patch.overlay('other')==nil)
local video='#!/bin/bash\nexport SDL_VIDEODRIVER="sdl2"\nexport SDL3SHIM_SDL2_VIDEODRIVER="kmsdrm"\n'
local fixed_video=patch.apply(video,'/userdata/roms/ports','super-mario-strikers')
assert(fixed_video:find('SDL3SHIM_SDL2_VIDEODRIVER="mali"',1,true))
assert(fixed_video:find('SDL_VIDEO_EGL_DRIVER="/usr/lib/libmali.so"',1,true))
assert(patch.apply(fixed_video,'/userdata/roms/ports','super-mario-strikers')==fixed_video)
local vmfile=base..'/overcommit-fixture'
write(vmfile,'0\n')
local memory_launcher=fixed_video:gsub('/proc/sys/vm/overcommit_memory',vmfile)
write(base..'/memory-restore.sh',memory_launcher..'test "$(cat '..vmfile..')" = 1 || exit 9\nexit 7\n')
assert(not run('bash '..base..'/memory-restore.sh'))
local vm=assert(io.open(vmfile,'rb'));assert(vm:read('*a')=='0\n');vm:close()
assert(patch.duplicate_strikers(fixed_video,video,'/userdata/roms/ports'))
assert(not patch.duplicate_strikers(fixed_video,video..'echo custom\n','/userdata/roms/ports'))
-- O pacote real traz o mesmo launcher na raiz e dentro de strikers/.
local sd=base..'/strikers_duplicate'
assert(run('mkdir -p '..sd..'/input/strikers '..sd..'/dest/strikers'))
write(sd..'/input/Super Mario Strikers.sh',video)
write(sd..'/input/strikers/Super Mario Strikers.sh',video)
write(sd..'/input/strikers/data','fixture')
write(sd..'/dest/strikers/Super Mario Strikers.sh',video)
assert(run('cd '..sd..'/input && zip -qr '..sd..'/fixture.zip .'))
messages={}
assert(loadfile(source..'/threads/install_thread.lua'))({
  name='Strikers',slug='super-mario-strikers',tmp_dir=base..'/work',ports_dir=sd..'/dest',
  local_file=sd..'/fixture.zip',mode='port',margin=0,protected={},knulli=true,
  script_backup_dir=base..'/backups',out_channel='out',in_channel='in',passwords={},preapproved=true
})
assert(messages[#messages].t=='done')
assert(not exists(sd..'/dest/strikers/Super Mario Strikers.sh'))
assert(exists(sd..'/dest/Super Mario Strikers.sh'))
assert(patch.overlay('ducktales-remastered').size==14502402)
-- Paper Mario (Paperboat): launcher do pacote R36S adaptado ao Knulli.
local paper=[[#!/bin/bash
[ -z "$directory" ] && directory="roms"
GAMEDIR=/$directory/ports/paperboat
BINARY="Paperboat"
LD_LIBRARY_PATH=/ports/paperboat/libs

cd "$GAMEDIR"

export SDL_VIDEODRIVER=kmsdrm
export SDL_RENDER_DRIVER=opengles2
export SDL_VIDEO_EGL_DRIVER=/usr/lib/aarch64-linux-gnu/libMali.so
export SDL_VIDEO_GL_DRIVER=/usr/lib/aarch64-linux-gnu/libMali.so

$ESUDO chmod +x ./$BINARY
./$BINARY
]]
local fixed_paper=patch.apply(paper,'/userdata/roms/ports','paper-mario')
assert(fixed_paper:find('export LD_LIBRARY_PATH="$GAMEDIR/libs:$LD_LIBRARY_PATH"',1,true))
assert(not fixed_paper:find('kmsdrm',1,true))
assert(not fixed_paper:find('aarch64-linux-gnu',1,true))
assert(fixed_paper:find('SDL_VIDEO_EGL_DRIVER=/usr/lib/libmali.so\n',1,true))
assert(fixed_paper:find('# PORTHUB_PAPERBOAT_MENU\n',1,true) < fixed_paper:find('$ESUDO chmod',1,true))
assert(patch.apply(fixed_paper,'/userdata/roms/ports','paper-mario')==fixed_paper)
assert(patch.apply(paper,'/userdata/roms/ports','other'):find('kmsdrm',1,true))
write('/tmp/paper-patched.sh',fixed_paper)
assert(run('bash -n /tmp/paper-patched.sh'))
local cfgdir=base..'/papercfg'
assert(run('mkdir -p '..cfgdir))
write(cfgdir..'/paperboat.cfg.json','{"gOpenMenu": 1,\n "Menu": 1,\n "Other": 1}')
local menu_line=fixed_paper:match('\n(%[ %-f paperboat%.cfg%.json %][^\n]*)')
assert(run('cd '..cfgdir..' && '..menu_line))
local cf=assert(io.open(cfgdir..'/paperboat.cfg.json','rb'));local ctext=cf:read('*a');cf:close()
assert(ctext=='{"gOpenMenu": 0,\n "Menu": 0,\n "Other": 1}', ctext)
assert(patch.overlay('paper-mario').size==1018454)
print('PASS launcher Paper Mario')

-- Geral (ex.: Need for Speed Underground): sem sudo no Knulli e sem kmsdrm no H700.
local nfs=[[#!/bin/bash
ESUDO="${ESUDO:-sudo}"
if true; then
  $ESUDO PORTHUB_T1=ok sh -c 'printf "%s\n" "$PORTHUB_T1"' > "$OUT"
  sudo tee -a "$OUT" > /dev/null <<< "tee-ok"
fi
export SDL_VIDEODRIVER=kmsdrm
echo "driver=${SDL_VIDEODRIVER:-padrao}" >> "$OUT"
]]
local fixed_nfs=patch.apply(nfs,'/userdata/roms/ports','need-for-speed-underground')
assert(fixed_nfs:find('#!/bin/bash\n# PORTHUB_NOSUDO',1,true)==1)
assert(fixed_nfs:find('\nif [ -e /dev/dri ]; then export SDL_VIDEODRIVER=kmsdrm; fi\n',1,true))
assert(patch.apply(fixed_nfs,'/userdata/roms/ports','need-for-speed-underground')==fixed_nfs)
write(base..'/nfs.sh',fixed_nfs)
local out=base..'/nfs.out'
-- PATH sem sudo simula o Knulli
assert(run('mkdir -p '..base..'/nosudo && for c in bash sh env tee printf cat; do ln -sf "$(command -v $c)" '..base..'/nosudo/$c; done'))
assert(run('OUT='..out..' PATH='..base..'/nosudo bash '..base..'/nfs.sh'))
local nf=assert(io.open(out,'rb'));local ntext=nf:read('*a');nf:close()
local want_driver=exists('/dev/dri') and 'kmsdrm' or 'padrao'
assert(ntext=='ok\ntee-ok\ndriver='..want_driver..'\n', ntext)
local nfs_exit='#!/bin/bash\n./nfsu1.aarch64 > log.txt 2>&1\nEXIT_CODE=$?\nexit $EXIT_CODE\n'
local fixed_exit=patch.apply(nfs_exit,'/userdata/roms/ports','need-for-speed-underground')
assert(fixed_exit:find('EXIT_CODE=$?\n# PORTHUB_GPTK_FINISH\ncommand -v pm_gptokeyb_finish',1,true))
assert(patch.apply(fixed_exit,'/userdata/roms/ports','need-for-speed-underground')==fixed_exit)
assert(not patch.apply(nfs_exit,'/userdata/roms/ports','x'):find('GPTK_FINISH',1,true))
-- Undertale (box86): PortMaster do Knulli, saves via mount --bind, gl4es sem GBM.
local ut=[[#!/bin/bash
if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi
source $controlfolder/control.txt
GAMEDIR="/$directory/ports/undertale"
export LIBGL_FB=4
cd $GAMEDIR
$ESUDO rm -rf ~/.config/UNDERTALE
$ESUDO ln -s /$GAMEDIR/conf/UNDERTALE ~/.config/
$BINDIR/box86 $GAMEDIR/runner 2>&1 | tee $GAMEDIR/log.txt
$ESUDO kill -9 $(pidof gptokeyb)
]]
local fixed_ut=patch.apply(ut,'/userdata/roms/ports','undertale')
assert(fixed_ut:find('elif [ -d "${XDG_DATA_HOME:-$HOME/.local/share}/PortMaster/" ]; then\n  controlfolder="${XDG_DATA_HOME:-$HOME/.local/share}/PortMaster"\nelse\n  controlfolder="/userdata/roms/ports/PortMaster"\nfi',1,true))
assert(not fixed_ut:find('rm -rf',1,true) and not fixed_ut:find('ln -s',1,true))
assert(fixed_ut:find('mount --bind "$GAMEDIR/conf/UNDERTALE" "$CONFDIR"',1,true))
local um=fixed_ut:find('umount "$CONFDIR"\n$ESUDO kill -9',1,true)
assert(um and um > fixed_ut:find('box86 $GAMEDIR/runner',1,true))
assert(fixed_ut:find('\nif [ -e /dev/dri ]; then export LIBGL_FB=4; fi\n',1,true))
assert(patch.apply(fixed_ut,'/userdata/roms/ports','undertale')==fixed_ut)
write('/tmp/ut-patched.sh',fixed_ut)
assert(run('bash -n /tmp/ut-patched.sh'))
-- Outros ports: so a busca do PortMaster muda.
local other_ut=patch.apply(ut,'/userdata/roms/ports','x')
assert(other_ut:find('.local/share}/PortMaster/',1,true) and other_ut:find('rm -rf',1,true))
-- Launcher que ja procura em XDG fica igual.
local xdg='#!/bin/bash\nif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then\n  controlfolder="$XDG_DATA_HOME/PortMaster"\nelse\n  controlfolder="/roms/ports/PortMaster"\nfi\n'
assert(not patch.apply(xdg,'/userdata/roms/ports','x'):find('.local/share',1,true))
print('PASS launcher Undertale e PortMaster em ~/.local/share')
-- Sem "sudo" no launcher nada e inserido.
assert(not patch.apply('#!/bin/bash\necho oi\n','/userdata/roms/ports','x'):find('PORTHUB_NOSUDO',1,true))
print('PASS launcher sem sudo e sem kmsdrm')
assert(patch.version_at_least('0.5.9.16','0.5.9'))
assert(patch.version_at_least('0.5.10','0.5.9'))
assert(not patch.version_at_least('0.5.8.15','0.5.9'))
assert(not patch.version_at_least(nil,'0.5.9'))
print('TODOS OS TESTES PASSARAM')
