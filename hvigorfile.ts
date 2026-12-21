// @ts-nocheck
import { appTasks, OhosPluginId, OhosAppContext } from '@ohos/hvigor-ohos-plugin';
import { hvigor } from '@ohos/hvigor';
import { join } from 'node:path';
import applyLocalSigning from '../HAR/local-signing.cjs';

hvigor.afterNodeEvaluate((node) => {
  if (node !== hvigor.getRootNode()) return;
  const context = hvigor.getRootNode().getContext(OhosPluginId.OHOS_APP_PLUGIN) as OhosAppContext;
  const profile = context.getBuildProfileOpt();
  const local = applyLocalSigning(profile, join(context.getProjectPath(), 'build-profile.local.json'));
  if (local !== profile) context.setBuildProfileOpt(local);
});

export default {
  system: appTasks, /* Built-in plugin of Hvigor. It cannot be modified. */
  plugins: []       /* Custom plugin to extend the functionality of Hvigor. */
}
