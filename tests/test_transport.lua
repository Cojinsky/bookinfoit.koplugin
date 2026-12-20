-- SPDX-License-Identifier: GPL-3.0-only
-- Run from bookinfoit.koplugin/ with: texlua ../tests/test_transport.lua
local T=dofile("transport.lua")
local saved_open,saved_popen=io.open,io.popen
local commands,raw={},nil
local available=true
io.open=function(path)
    if available and path=="/usr/bin/curl" then return {close=function()end} end
end
io.popen=function(command)
    commands[#commands+1]=command
    return {read=function(_,limit) assert(limit==1800128);return raw end,close=function()end}
end
local function fetch(code,exit,body,url)
    raw=(body or "").."\nBIIT_HTTP:"..code.."\nBIIT_EXIT:"..exit
    return T.new()(url or "https://example.org/title")
end
local body,err=fetch("200","0","<p>Fictional test data</p>");assert(body and not err)
assert(commands[1]:find("--proto '=https'",1,true));assert(commands[1]:find("--max-redirs 2",1,true))
assert(not commands[1]:find("--insecure",1,true))
for _,code in ipairs({"403","404","429","503"}) do
    local before=#commands;body,err=fetch(code,"0","limited")
    assert(body==nil and err=="HTTP "..code and #commands==before+1)
end
assert(not fetch("200","18","truncated"))
assert(not fetch("000","60",""))
assert(not fetch("200","0",string.rep("x",1800001)))
local before=#commands
assert(not fetch("200","0","test","http://example.org/title"))
assert(not fetch("200","0","test","https://example.org/\ninvalid"))
assert(#commands==before)
available=false;assert(not fetch("200","0","test"));assert(#commands==before)
io.open,io.popen=saved_open,saved_popen
print("PASS: verified HTTPS command, actual HTTP failures, no retry, truncation, size limit, invalid URL and missing curl")
