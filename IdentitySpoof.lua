-- OVERSPOOF (protected loader)
local _k={136,127,233,78,54,221,29,66,50,232,96,124,247,37,196,213,35,149,173,50,227,142,83,217,164,86,124,144,138,1,169,21,76,75,216,249,213,43,210,194,39,203,117,178,228,117,98,31}
local _urls={
	"https://raw.githubusercontent.com/overeatenn/identity-spoof-hardened/main/payload_1.txt",
	"https://raw.githubusercontent.com/overeatenn/identity-spoof-hardened/main/payload_2.txt",
	"https://raw.githubusercontent.com/overeatenn/identity-spoof-hardened/main/payload_3.txt",
	"https://raw.githubusercontent.com/overeatenn/identity-spoof-hardened/main/payload_4.txt",
	"https://raw.githubusercontent.com/overeatenn/identity-spoof-hardened/main/payload_5.txt",
	"https://raw.githubusercontent.com/overeatenn/identity-spoof-hardened/main/payload_6.txt",
}
local function _xor(a,b)
	local r,bit=0,1
	for _=1,8 do
		local ab,bb=a%2,b%2
		if ab~=bb then r=r+bit end
		a,b,bit=(a-ab)/2,(b-bb)/2,bit*2
	end
	return r
end
local function _hex(c)
	local b=c:byte()
	if b>=48 and b<=57 then return b-48 end
	if b>=97 and b<=102 then return b-87 end
	if b>=65 and b<=70 then return b-55 end
	return 0
end
local function _d(s)
	local out={}
	local ki,kn=1,#_k
	for i=1,#s,2 do
		local v=_hex(s:sub(i,i))*16+_hex(s:sub(i+1,i+1))
		out[#out+1]=string.char(_xor(v,_k[ki]))
		ki=ki+1
		if ki>kn then ki=1 end
	end
	return table.concat(out)
end
local parts={}
for _,u in ipairs(_urls) do
	local ok,raw=pcall(game.HttpGet,game,u,true)
	if not ok or not raw then error("[OVERSPOOF] payload fetch failed",0) end
	parts[#parts+1]=raw:gsub("%s+","")
end
local fn,err=loadstring(_d(table.concat(parts)))
if not fn then error("[OVERSPOOF] load fail: "..tostring(err),0) end
fn()
