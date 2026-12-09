const {lua,lauxlib,lualib,to_luastring}=require('fengari');
const fs=require('fs');
const L=lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
function dostr(code,name){ if(lauxlib.luaL_loadbuffer(L,to_luastring(code),null,to_luastring(name))!==0) throw new Error(lua.lua_tojsstring(L,-1)); }
// driver -> _ , handlers as globals
dostr(fs.readFileSync('driver.lua','utf8'),'driver'); if(lua.lua_pcall(L,0,2,0)!==0) throw new Error(lua.lua_tojsstring(L,-1));
lua.lua_setglobal(L,to_luastring('HANDLERS')); lua.lua_setglobal(L,to_luastring('ATT_'));
for(const f of process.argv.slice(3)){
  const src=fs.readFileSync(f); let s=src; if(s[0]===0xEF) s=s.slice(3);
  if(lauxlib.luaL_loadbuffer(L,s,null,to_luastring('@'+f))!==0) throw new Error(lua.lua_tojsstring(L,-1));
  lua.lua_pushstring(L,to_luastring('AllTheThings')); lua.lua_getglobal(L,to_luastring('ATT_'));
  if(lua.lua_pcall(L,2,0,0)!==0) throw new Error(f+': '+lua.lua_tojsstring(L,-1));
  console.error('loaded',f);
}
dostr(fs.readFileSync(process.argv[2],'utf8'),'extract'); if(lua.lua_pcall(L,0,1,0)!==0) throw new Error(lua.lua_tojsstring(L,-1));
fs.writeFileSync('out.lua', lua.lua_tojsstring(L,-1));
console.error('done');
