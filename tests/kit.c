/* C ABI consumer. Run only against an isolated simulator fixture. */
#include "CueframeKit.h"
#include <assert.h>
#include <stdio.h>
#include <objc/runtime.h>
#include <objc/message.h>
int main(int argc, char **argv) {
  assert(argc==2);
  const char *base=argv[1];
  assert(cue_status()==0);
  assert(!cue_background(""));
  assert(!cue_observe(0,true)); assert(!cue_install(0,base,"Test",300,600,false));
  id (*call)(id,SEL)=(void *)objc_msgSend;
  id view=call((id)objc_getClass("UIView"),sel_registerName("new"));
  assert(view);
  assert(cue_observe((uint64_t)view,true));
  assert(cue_observe((uint64_t)view,true));
  assert(cue_observe((uint64_t)view,false));
  assert(cue_install((uint64_t)view,base,"Test",300,600,false));
  cue_uninstall((uint64_t)view);
  call(view,sel_registerName("release"));
  assert(cue_timeline(base,"Mobile checkout",300,600));
  assert(cue_status()==2);
  assert(!cue_timeline(base,"Other",1,1));
  cue_note(0,"cart","two");
  cue_note(2,"","Checkout");
  cue_note(1,"","");
  cue_note(3,"","Submit");
  cue_touch(2,0,150,100,"Submit");
  cue_touch(2,2,151,100,"");
  cue_stroke(true,11,22);
  cue_stroke(false,30,40);
  assert(cue_commit());
  assert(cue_status()==4);
  assert(!cue_commit());
  assert(cue_pack(base));
  assert(!cue_submit(base,"http://localhost:9000","short"));
  assert(!cue_delivery(base,"http://localhost:9000","short"));
  cue_delivery_off();
  assert(!blood_last_trap_code());
  puts("Timeline, touches, markers, strokes and outbox passed");
  return 0;
}
