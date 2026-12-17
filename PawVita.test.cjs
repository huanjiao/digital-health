const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
// Test the engine distributed in this repository's self-contained demo.
const page=fs.readFileSync(require('node:path').join(__dirname,'pawvita.html'),'utf8');
const src=page.split('<script id="engine">')[1].split('</script>')[0];
const engine=Function(src+';return typeof Paw==="undefined"? {}:Paw')();
const base={minutes:15,place:'any',preference:'walk'};
test('PawVita returns an inspectable result',()=>assert.equal(typeof engine.decide,'function'));
if(engine.decide){
  test('exact limit admitted; one minute less eliminates park walk',()=>{
    assert.equal(engine.decide(base).winner.id,'park');
    assert.equal(engine.decide({...base,minutes:14}).winner.id,'hall');
  });
  test('indoor setting excludes park even when walk is preferred',()=>{
    assert.equal(engine.decide({...base,place:'in'}).winner.id,'hall');
  });
  test('a preference outweighs extra time',()=>{
    assert.equal(engine.decide({...base,preference:'stretch'}).winner.id,'flow');
  });
  test('ties are resolved by ID, independent of catalog order',()=>{
    const input={minutes:10,preference:'none',place:'any'};
    assert.equal(engine.decide(input).winner.id,'flow');
    assert.equal(engine.decide(input,[...engine.catalog].reverse()).winner.id,'flow');
  });
  test('does not silently relax constraints',()=>{
    assert.equal(engine.decide({...base,minutes:0}).winner,null);
    assert.equal(engine.decide({...base,minutes:2}).winner,null);
    assert.equal(engine.decide({...base,minutes:3}).winner.id,'chair');
  });
  test('invalid times and categorical values fail closed',()=>{
    for(const minutes of [NaN,-1,21,3.5,null,'5']) assert.throws(()=>engine.decide({...base,minutes}));
    assert.throws(()=>engine.decide({...base,place:'unknown'}));
    assert.throws(()=>engine.decide({...base,preference:'constructor'}));
  });
  test('all 189 scenarios are deterministic, feasible and auditable',()=>{
    for(let minutes=0;minutes<=20;minutes++)for(const place of ['any','in','out'])for(const preference of ['none','walk','stretch']){
      const input=Object.freeze({minutes,place,preference});
      const result=engine.decide(input);
      assert.deepEqual(engine.decide(input),result);
      assert.equal(result.frames.length,5);
      const allowed=engine.catalog.filter(a=>a.min<=minutes && (place==='any'||a.place==='any'||a.place===place));
      const score=a=>a.min+(a.kind===preference?25:0);
      allowed.sort((a,b)=>score(b)-score(a)||a.id.localeCompare(b.id));
      assert.equal(result.winner?.id,allowed[0]?.id);
      for(const row of result.frames[4].rows){
        assert.equal(row.reason===null,allowed.some(a=>a.id===row.id));
        assert.equal(row.score,row.reason?null:score(row));
      }
      assert.equal(result.frames[0].rows.some(r=>r.score!==null||r.reason!==null),false);
    }
  });
  test('seeking pauses playback and replay wraps from last to first',()=>{
    assert.deepEqual(engine.transition({index:4,playing:false},'play'),{index:0,playing:true});
    assert.deepEqual(engine.transition({index:2,playing:true},'seek',3),{index:3,playing:false});
    assert.deepEqual(engine.transition({index:3,playing:true},'tick'),{index:4,playing:false});
    assert.deepEqual(engine.transition({index:2,playing:false},'tick'),{index:2,playing:false});
  });
}
