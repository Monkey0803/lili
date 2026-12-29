import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { writeSegment, requestSegments } from '../data/Transport';
import { Recent } from '../data/Recent';
import { ACTIONS, draftError, Clip, MINIMUMS, parseClips, Rules, TYPES } from './Segments';

export function readRules(store: Recent, uid: string): Rules {
  const rules = new Rules();
  rules.enabled = store.setting(uid, 'segments', false);
  rules.minimum = store.option(uid, 'segments.minimum', MINIMUMS, 0);
  rules.modes = store.segmentModes(uid, rules.modes);
  return rules;
}

interface Submission { category: string; actionType: string; segment: number[] }

let failures = 0;
let blockedUntil = 0;

@Observed
export class SegmentService {
  status: string = '';
  rows: Clip[] = [];
  private generation: number = 0;

  private bvid: string = '';
  private cid: number = 0;
  private writing: boolean = false;
  private submitted: Clip[] = [];

  async contribute(store: preferences.Preferences, uid: string, clip: Clip, duration: number,
    vote: number = -1, category: number = -1): Promise<string> {
    if (this.status || !this.bvid || !this.cid) { return '请先查询当前片段'; }
    if (this.writing) { return '正在提交'; }
    const correcting = category !== -1;
    const voting = vote !== -1 || correcting;
    if (voting) {
      if (correcting && (category === clip.kind || !ACTIONS[category]?.includes(clip.action))) {
        return '请选择与处理方式匹配的类别';
      }
      if (!clip.uuid || (!correcting && ![0, 1].includes(vote)) || !this.rows.some((row: Clip) => row.uuid === clip.uuid)) {
        return '片段已变化，请刷新';
      }
    } else {
      const error = draftError(clip, duration, this.rows.concat(this.submitted));
      if (error) { return error; }
    }
    const token = this.generation;
    const owner = 'segments.contributor.' + (uid || 'guest');
    const key = owner + '.' + this.bvid + '.' + this.cid + '.' +
      (voting ? (correcting ? 'category.' : 'vote.') + clip.uuid : clip.start + '-' + clip.end);
    this.writing = true;
    let sent = false;
    let reserved = false;
    try {
      const previous = store.getSync(key, '');
      if (previous === 'exists') { return '片段已存在，请刷新核对'; }
      if (previous === 'done') { return '已提交，请刷新核对'; }
      if (previous === 'pending') { return '上次结果未确认，请刷新核对，避免重复提交'; }
      let id = store.getSync(owner, '') as string;
      if (!id) {
        id = (util.generateRandomUUID() + util.generateRandomUUID()).replace(/-/g, '');
        store.putSync(owner, id);
      }
      const item: Submission = { category: TYPES[clip.kind], actionType: clip.action,
        segment: [clip.start / 1000, clip.end / 1000] };
      const body = correcting ? JSON.stringify({ userID: id, UUID: clip.uuid, category: TYPES[category] }) :
        voting ? JSON.stringify({ userID: id, UUID: clip.uuid, type: vote }) :
        JSON.stringify({ videoID: this.bvid, cid: String(this.cid), userID: id, userAgent: 'Lili',
          videoDuration: duration / 1000, segments: [item] });
      // Reserve before sending so even process death after POST cannot cause a blind retry.
      store.putSync(key, 'pending');
      reserved = true;
      await store.flush();
      if (token !== this.generation) { return ''; }
      sent = true;
      const code = await writeSegment(voting, body);
      if (code >= 200 && code < 300) {
        if (!voting && token === this.generation) { this.submitted.push(clip); }
        if (store.getSync(owner, '') !== id) { return ''; }
        store.putSync(key, 'done');
        await store.flush();
        return voting ? '投票成功' : '已提交，请刷新核对';
      }
      if (code === 409) {
        if (store.getSync(owner, '') !== id) { return ''; }
        store.putSync(key, 'exists');
        await store.flush();
        return '片段已存在，请刷新核对';
      }
      if ([400, 401, 403, 404, 422, 429].includes(code)) {
        store.deleteSync(key);
        await store.flush();
        return '提交被拒绝（' + code + '）';
      }
      return '结果未确认，请刷新核对，避免重复提交';
    } catch (_) {
      return sent ? '结果未确认，请刷新核对，避免重复提交' : '无法保存提交记录，未发送';
    } finally {
      if (!sent && reserved) {
        try {
          if (store.getSync(key, '') === 'pending') { store.deleteSync(key); await store.flush(); }
        } catch (_) { console.warn('Lili segment reservation unavailable'); }
      }
      if (token === this.generation) { this.writing = false; }
    }
  }

  clear(): void {
    this.bvid = '';
    this.cid = 0;
    this.submitted = [];
    this.writing = false;
    this.generation++;
    this.rows = [];
    this.status = '';
  }

  async load(bvid: string, cid: number, retry: boolean = false): Promise<void> {
    this.clear();
    this.bvid = bvid;
    this.cid = cid;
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
