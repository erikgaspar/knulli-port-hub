-- Adaptacoes de launchers do catalogo R36S para o Knulli.
local M = {}

function M.overlay(slug)
  if slug == "paper-mario" then
    -- Paperboat foi compilado para um sistema mais novo: libs do Debian 13.
    return { name = "paperboat-knulli-libs-1.zip", label = "Paper Mario: bibliotecas", size = 1018454,
      url = "https://github.com/erikgaspar/knulli-port-hub/releases/download/compat-paperboat-1/paperboat-knulli-libs-1.zip",
      sha256 = "483bb07d72602866c8ebd2167db08f75bea13499b4ba40be988b03d5307b2bdc" }
  end
  if slug == "super-mario-strikers" then
    return { name = "strikers-1.3.0.zip", label = "Mario Strikers 1.3.0", size = 16035370,
      url = "https://github.com/jbcgames/smstrikers-rk3326/releases/download/v1.3.0/strikers-arkos-v1.3.0.zip",
      sha256 = "6a45b8ba193c17867427966a2e12f2adbc34ce894c5c666422ac5ec217f9a239" }
  end
  if slug ~= "ducktales-remastered" then return nil end
  return { name = "ducktales-1.1.11.zip", label = "DuckTales 1.1.11", size = 14502402,
    url = "https://github.com/NextOs-Ports/nextos-universal-ports/releases/download/ducktales-v1.1.11/ducktales.zip",
    sha256 = "9922ea45a9c409089f9ba1bf97fbf96240746d5e138e691246a5db68243257c0" }
end

function M.version_at_least(current, minimum)
  if type(current) ~= "string" or type(minimum) ~= "string"
      or not current:match("^%d[%d%.]*$") or not minimum:match("^%d[%d%.]*$") then return false end
  local a, b = {}, {}
  for n in current:gmatch("%d+") do a[#a + 1] = tonumber(n) end
  for n in minimum:gmatch("%d+") do b[#b + 1] = tonumber(n) end
  for i = 1, math.max(#a, #b) do
    if (a[i] or 0) ~= (b[i] or 0) then return (a[i] or 0) > (b[i] or 0) end
  end
  return true
end

function M.apply(text, ports_dir, slug)
  -- Somente scripts de texto; nunca modifica dados ou executaveis do port.
  if not text or text:find("\0", 1, true) then return text end
  -- Launchers V7 ja encontram o Knulli e podem ter integridade verificada.
  if text:find("NXV7_PORT=", 1, true) and text:find("/userdata/roms/ports", 1, true) then return text end
  local patched = text:gsub("([\"'%s=])/roms/ports()", function(prefix, after)
    local next_char = text:sub(after, after)
    if next_char ~= "" and not next_char:match("[/\"'%s;)]") then return prefix .. "/roms/ports" end
    return prefix .. ports_dir
  end)
  if slug == "paper-mario" then
    local function plain(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
    local function swap(old, new) patched = patched:gsub(plain(old), (new:gsub("%%", "%%%%"))) end
    -- libs do pacote de compatibilidade ficam em paperboat/libs
    swap("\nLD_LIBRARY_PATH=/ports/paperboat/libs\n", '\nexport LD_LIBRARY_PATH="$GAMEDIR/libs:$LD_LIBRARY_PATH"\n')
    -- H700 nao tem kmsdrm; o SDL do Knulli usa o driver "mali" padrao
    swap("\nexport SDL_VIDEODRIVER=kmsdrm\n", "\n")
    swap("/usr/lib/aarch64-linux-gnu/libMali.so", "/usr/lib/libmali.so")
    if not patched:find("# PORTHUB_PAPERBOAT_MENU", 1, true) then
      -- o menu do ImGui (L3) fica salvo aberto e cobre o jogo na abertura seguinte
      patched = patched:gsub("\n(%$ESUDO chmod %+x)", "\n# PORTHUB_PAPERBOAT_MENU\n"
        .. "[ -f paperboat.cfg.json ] && sed -i 's/\"Menu\":[[:space:]]*1/\"Menu\": 0/; "
        .. "s/\"gOpenMenu\":[[:space:]]*1/\"gOpenMenu\": 0/' paperboat.cfg.json\n\n%1", 1)
    end
  end
  if slug == "super-mario-strikers" then
    if not patched:find("# PORTHUB_STRIKERS_OVERCOMMIT", 1, true) then
      local block = '# PORTHUB_STRIKERS_OVERCOMMIT\n'
        .. 'PORTHUB_OLD_OVERCOMMIT=$(cat /proc/sys/vm/overcommit_memory)\n'
        .. 'trap \'printf "%s\\n" "$PORTHUB_OLD_OVERCOMMIT" > /proc/sys/vm/overcommit_memory\' EXIT\n'
        .. "printf '1\\n' > /proc/sys/vm/overcommit_memory\n"
      patched = patched:gsub("^(#![^\n]*\n)", function(first) return first .. block end, 1)
    end
    patched = patched:gsub('SDL3SHIM_SDL2_VIDEODRIVER="kmsdrm"', 'SDL3SHIM_SDL2_VIDEODRIVER="mali"')
    if not patched:find('export SDL_VIDEO_EGL_DRIVER=', 1, true) then
      patched = patched:gsub('export SDL_VIDEODRIVER="sdl2"',
        'export SDL_VIDEO_EGL_DRIVER="/usr/lib/libmali.so"\nexport SDL_VIDEO_GL_DRIVER="/usr/lib/libmali.so"\nexport SDL_VIDEODRIVER="sdl2"', 1)
    end
    -- O pacote inclui o driver do RK3326. No H700 usa o driver do sistema.
    patched = patched:gsub('\nif %[%s*%-f "%$GAMEDIR/libs%.aarch64/libmali%-bifrost%-g31%-rxp0%-gbm%.so" %]; then',
      '\nif [ -f "/usr/lib/libmali.so" ]; then\n  MALI_BLOB="/usr/lib/libmali.so"\nelif [ -f "$GAMEDIR/libs.aarch64/libmali-bifrost-g31-rxp0-gbm.so" ]; then')
  end
  if slug == "undertale" and not patched:find("# PORTHUB_UNDERTALE_BIND", 1, true) then
    -- Cartao exFAT nao aceita symlink; o rm -rf original apagaria os saves
    -- se a pasta ainda estivesse montada. Usa mount --bind e desmonta ao sair.
    patched = patched:gsub("\n[ \t]*%$ESUDO rm %-rf ~/%.config/UNDERTALE[ \t\r]*\n[ \t]*%$ESUDO ln %-s [^\n]*UNDERTALE ~/%.config/?[ \t\r]*\n",
      "\n# PORTHUB_UNDERTALE_BIND\nCONFDIR=\"$HOME/.config/UNDERTALE\"\n"
      .. "mkdir -p \"$GAMEDIR/conf/UNDERTALE\" \"$HOME/.config\"\n"
      .. "grep -qs \" $CONFDIR \" /proc/mounts && umount \"$CONFDIR\"\n"
      .. "if [ -L \"$CONFDIR\" ]; then rm -f \"$CONFDIR\"; fi\n"
      .. "mkdir -p \"$CONFDIR\" && mount --bind \"$GAMEDIR/conf/UNDERTALE\" \"$CONFDIR\"\n", 1)
    patched = patched:gsub("\n(%$ESUDO kill %-9 %$%(pidof gptokeyb%))",
      "\ngrep -qs \" $CONFDIR \" /proc/mounts && umount \"$CONFDIR\"\n%1", 1)
    -- gl4es: LIBGL_FB=4 usa GBM/DRM, que o H700 nao tem; sem ele usa o EGL do SDL
    patched = patched:gsub("\nexport LIBGL_FB=4[ \t\r]*\n", "\nif [ -e /dev/dri ]; then export LIBGL_FB=4; fi\n", 1)
  end
  if slug == "need-for-speed-underground" and not patched:find("# PORTHUB_GPTK_FINISH", 1, true) then
    -- O gptokeyb fica aberto ao sair (no ArkOS o systemctl limpa); no Knulli
    -- ele prende a saida do launcher e o ES acha que o jogo segue aberto.
    patched = patched:gsub("\nEXIT_CODE=%$%?\n", "\nEXIT_CODE=$?\n# PORTHUB_GPTK_FINISH\n"
      .. "command -v pm_gptokeyb_finish >/dev/null 2>&1 && pm_gptokeyb_finish\n", 1)
  end
  -- Geral: launchers antigos nao procuram o PortMaster em ~/.local/share, que
  -- e onde ele fica no Knulli; sem control.txt o $directory fica vazio.
  if not patched:find(".local/share/PortMaster", 1, true) and not patched:find("XDG_DATA_HOME", 1, true) then
    local pm = ports_dir:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0") .. "/PortMaster"
    patched = patched:gsub("\n([ \t]*)else([ \t\r]*\n)([ \t]*)controlfolder=\"" .. pm .. "\"",
      function(i1, nl, i2)
        return "\n" .. i1 .. "elif [ -d \"${XDG_DATA_HOME:-$HOME/.local/share}/PortMaster/\" ]; then" .. nl
          .. i2 .. "controlfolder=\"${XDG_DATA_HOME:-$HOME/.local/share}/PortMaster\"" .. nl
          .. i1 .. "else" .. nl .. i2 .. "controlfolder=\"" .. ports_dir .. "/PortMaster\""
      end, 1)
  end
  -- Geral: launchers do ArkOS forcam kmsdrm, que o H700 nao tem (sem /dev/dri);
  -- o SDL do Knulli usa o driver "mali" padrao. Continua valendo onde ha DRM.
  patched = patched:gsub("(\n[ \t]*)export SDL_VIDEODRIVER=([\"']?)kmsdrm%2([ \t\r]*\n)",
    "%1if [ -e /dev/dri ]; then export SDL_VIDEODRIVER=kmsdrm; fi%3")
  -- Geral: o Knulli roda como root e nao tem sudo; launchers do ArkOS chamam
  -- "sudo cmd" e "$ESUDO VAR=x cmd". env cobre os dois casos.
  if not patched:find("# PORTHUB_NOSUDO", 1, true)
      and (patched:find("%f[%w_]sudo[ \t]") or patched:find("ESUDO:%-sudo")) then
    local shim = "# PORTHUB_NOSUDO: Knulli roda como root e nao tem sudo\n"
      .. "command -v sudo >/dev/null 2>&1 || sudo() { env \"$@\"; }\n"
    patched = patched:gsub("^(#![^\n]*\n)", function(first) return first .. shim end, 1)
  end
  return patched
end

function M.duplicate_strikers(root_text, nested_text, ports_dir)
  if not root_text or not nested_text then return false end
  return M.apply(root_text, ports_dir, "super-mario-strikers"):gsub("\r\n", "\n")
    == M.apply(nested_text, ports_dir, "super-mario-strikers"):gsub("\r\n", "\n")
end

return M
