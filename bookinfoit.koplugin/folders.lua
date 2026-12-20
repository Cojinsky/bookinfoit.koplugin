-- SPDX-License-Identifier: GPL-3.0-only
-- Same filter for browsing, counts and batch processing. Never follows symlinks.
local M={}
M.limit=100
local excluded={koreader=true,settings=true,plugins=true,patches=true,cache=true,fonts=true,backups=true,docsettings=true,system=true,resources=true}
local ext={epub=true,cbz=true,cbr=true,pdf=true,fb2=true,mobi=true,azw3=true}
function M.supported(name)
    return type(name)=='string' and ext[name:lower():match('%.(%w+)$') or ''] or false
end
function M.allowedName(name)
    return type(name)=='string' and name:sub(1,1)~='.' and not name:lower():match('%.sdr$') and not excluded[name:lower()] and name:lower()~='spidercat.azw3'
end
function M.safe(path)
    return type(path)=='string' and path:sub(1,1)=='/' and path~='/' and path~='/mnt' and path~='/mnt/us' and not path:lower():find('/koreader',1,true) and not path:find('/%.%./') and not path:match('/%.%.$') and not path:match('^/proc[/]?') and not path:match('^/sys[/]?') and not path:match('^/dev[/]?')
end
function M.list(path,fs)
    assert(M.safe(path),'cartella non consentita')
    local dirs,files={},{}
    for name in fs.dir(path) do
        if M.allowedName(name) then
            local f=path:gsub('/$','')..'/'..name
            local mode=fs.symlinkattributes(f,'mode')
            if mode=='directory' then dirs[#dirs+1]={name=name,path=f}
            elseif mode=='file' and M.supported(name) then files[#files+1]={name=name,path=f} end
        end
    end
    local function cmp(a,b) return a.name:lower()<b.name:lower() or (a.name:lower()==b.name:lower() and a.name<b.name) end
    table.sort(dirs,cmp);table.sort(files,cmp)
    return dirs,files
end
function M.scan(path,fs,limit)
    limit=limit or M.limit
    local files,unreadable={},0;local capped=false
    local function scan(dir,depth)
        if depth>16 then capped=true;return end
        local ok,dirs,books=pcall(M.list,dir,fs)
        if not ok then unreadable=unreadable+1;return end
        for _,b in ipairs(books) do
            if #files>=limit then capped=true;return end
            files[#files+1]=b.path
        end
        for _,d in ipairs(dirs) do
            if #files>=limit then capped=true;return end
            scan(d.path,depth+1)
        end
    end
    assert(M.safe(path),'cartella non consentita');scan(path,0)
    table.sort(files);return files,capped,unreadable
end
return M
