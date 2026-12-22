import { requestSegments } from '../data/Transport';
import { Recent } from '../personal/Recent';
import { Clip, MINIMUMS, parseClips, Rules, TYPES } from './Segments';

export function readRules(store: Recent, uid: string): Rules {
  const rules = new Rules();
  rules.enabled = store.setting(uid, 'segments', false);
  rules.minimum = store.option(uid, 'segments.minimum', MINIMUMS, 0);
  rules.modes = store.segmentModes(uid, rules.modes);
  return rules;
}

let failures = 0;
let blockedUntil = 0;

@Observed
export class SegmentService {
  status: string = '';
  rows: Clip[] = [];
  private generation: number = 0;

  clear(): void {
    this.generation++;
    this.rows = [];
    this.status = '';
  }

  async load(bvid: string, cid: number, retry: boolean = false): Promise<void> {
    this.clear();
    if (!retry && Date.now() < blockedUntil) { this.status = '暂时无法连接'; return; }
    const token = this.generation;
    this.status = '正在查询片段';
    try {
      const body = await requestSegments(bvid, cid, TYPES);
      if (token !== this.generation) { return; }
      this.rows = parseClips(body, cid);
      failures = 0;
      blockedUntil = 0;
      this.status = '';
    } catch (_) {
      if (token !== this.generation) { return; }
      if (++failures >= 3) { blockedUntil = Date.now() + 600000; }
      this.status = '查询失败';
    }
  }
}
