import { hapTasks, OhosPluginId, OhosHapContext } from '@ohos/hvigor-ohos-plugin';
import { hvigor } from '@ohos/hvigor';

// Declaring this restricted permission without a matching ACL prevents installation.
hvigor.afterNodeEvaluate((node) => {
  if (node.getNodeName() !== 'entry' || hvigor.getParameter().getExtParam('shortTermVideoShot') !== 'true') return;
  const context = node.getContext(OhosPluginId.OHOS_HAP_PLUGIN) as OhosHapContext;
  const config = context.getModuleJsonOpt();
  config.module.requestPermissions = [...(config.module.requestPermissions ?? []), {
    name: 'ohos.permission.SHORT_TERM_WRITE_IMAGEVIDEO',
    reason: '$string:video_screenshot_reason',
    usedScene: { abilities: ['EntryAbility'], when: 'inuse' }
  }];
  context.setModuleJsonOpt(config);
});

export default {
  system: hapTasks, /* Built-in plugin of Hvigor. It cannot be modified. */
  plugins: []       /* Custom plugin to extend the functionality of Hvigor. */
}
