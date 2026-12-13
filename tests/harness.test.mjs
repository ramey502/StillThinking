import test from 'node:test';
import assert from 'node:assert/strict';
import { apply, submission } from '../connectors/deepseek-harness.mjs';

const msg = {role:'user', source:{kind:'user'}, id:'m1',
  content:[{type:'text', text:'继续'}, {type:'image', data:'secret'}, {type:'text',text:'请说明原因'}]};
test('Harness only subscribes to claimed input and passes the human text blocks', () => {
  const events = [];
  apply({on(event) { events.push(event); }});
  assert.deepEqual(events, ['agent/inbox/claimed']);
  assert.deepEqual(submission(msg), {hook_event_name:'UserPromptSubmit', role:'user',
    origin:'user', turn_id:'m1', prompt:'继续\n请说明原因'});
});
test('Harness skips unknown sources, tool context, replies and empty input', () => {
  for (const kind of ['agent-message','agent-instructions','model','tool','cron',undefined]) {
    assert.equal(submission({...msg,source:{kind}}), undefined);
  }
  for (const override of [{id:''},{role:'assistant'},{content:[]},{content:[{type:'image'}]},
    {content:[{type:'text',text:'a'.repeat(20001)}]},{source:null}]) {
    assert.equal(submission({...msg,...override}), undefined);
  }
});
