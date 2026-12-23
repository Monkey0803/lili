import { MotionRuntime } from 'harmony_motion';
import type { MotionPreset } from 'harmony_motion';

export const preset = JSON.parse("{\"schemaVersion\":1,\"id\":\"VideoDetailExpand\",\"name\":\"封面展开\",\"style\":1,\"locked\":false,\"exitMs\":0,\"steps\":[{\"id\":\"cover\",\"target\":\"cover\",\"effect\":0,\"tempo\":3,\"duration\":0,\"offset\":0,\"after\":\"\",\"fraction\":1,\"curve\":0,\"distance\":24,\"damping\":0.68}]}") as MotionPreset;
export const runtime = new MotionRuntime(preset, ["cover","detail","controls"]);
