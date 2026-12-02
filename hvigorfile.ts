import { appTasks } from '@ohos/hvigor-ohos-plugin';

import { hvigor } from '@ohos/hvigor';

hvigor.afterNodeEvaluate(node => {
  for (const task of node.getAllTasks()) {
    if (/(?:package|sign|assemble)(?:Hap|App|Hsp|Har)|collectPackInfo/i.test(task.getName())) {
      task.beforeRun(() => { throw new Error('发布门禁拒绝开发工作区生成分发包'); });
    }
  }
});

export default {
  system: appTasks, /* Built-in plugin of Hvigor. It cannot be modified. */
  plugins: []       /* Custom plugin to extend the functionality of Hvigor. */
}
