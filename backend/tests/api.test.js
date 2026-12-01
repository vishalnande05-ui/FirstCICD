const test=require("node:test"),assert=require("node:assert/strict"),app=require("../server");let server,url;
test.before(async()=>{server=app.listen(0,"127.0.0.1");await new Promise(r=>server.once("listening",r));url=`http://127.0.0.1:${server.address().port}`});
test.after(async()=>new Promise(r=>server.close(r)));
test("health check",async()=>{const r=await fetch(url+"/api/health");assert.equal(r.status,200);assert.equal((await r.json()).status,"healthy")});
test("list tasks",async()=>{const r=await fetch(url+"/api/tasks");assert.equal(r.status,200);assert.ok(Array.isArray((await r.json()).tasks))});
test("reject blank title",async()=>{const r=await fetch(url+"/api/tasks",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({title:" "})});assert.equal(r.status,400)});
test("create task",async()=>{const r=await fetch(url+"/api/tasks",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({title:"test from CI"})});assert.equal(r.status,201);assert.equal((await r.json()).task.title,"test from CI")});