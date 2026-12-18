import { Discovery } from './Discovery';
import { Feed } from '../data/Feed';
import { LENGTH, Query, REGIONS, TYPES, USERS } from './Query';

const INK: string = '#191D2A';
const GRAY: string = '#687188';
const PINK: string = '#E93669';

@Component
export struct SearchPanel {
  @ObjectLink model: Discovery;
  @Prop text: string;
  submit: (word: string) => void = () => {};

  private clear(): void {
    this.getUIContext().showAlertDialog({
      title: '清空搜索历史？', message: '只会删除当前身份在本机的搜索词。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '清空', action: () => this.model.remove('') }
    });
  }

  @Builder
  history() {
    Row({ space: 18 }) {
      Text('搜索历史').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
      if (this.model.editing) {
        Text('清空').fontSize(14).fontColor(GRAY).height(42).onClick(() => this.clear())
      }
      Text(this.model.editing ? '完成' : '管理').height(42).fontSize(14).fontColor(PINK)
        .onClick(() => { this.model.editing = !this.model.editing; })
    }.width('100%')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.model.history, (word: string) => {
        Row({ space: 8 }) {
          Text(word).fontSize(14).fontColor(INK).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '74%' })
          if (this.model.editing) { Text('×').fontSize(17).fontColor(PINK) }
        }.height(35).padding({ left: 14, right: 14 }).backgroundColor('#EFF1F6').borderRadius(18)
          .margin({ right: 8, bottom: 8 }).onClick(() => {
            if (this.model.editing) { this.model.remove(word); } else { this.submit(word); }
          })
      }, (word: string) => word)
    }.width('100%')
  }

  build() {
    Scroll() {
      Column() {
        if (!this.text.trim()) {
          if (this.model.history.length) { this.history() }
          Row() {
            Text('热搜榜').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
            Text('刷新').fontSize(14).fontColor(PINK).height(44).onClick(() => this.model.input('', true))
          }.width('100%')
        } else {
          Text('搜索「' + this.text.trim() + '」').fontSize(15).fontColor(PINK).height(46)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').onClick(() => this.submit(this.text))
        }
        if (this.model.pending) {
          LoadingProgress().color(PINK).width(32).height(32)
        } else if (this.model.error) {
          Text('暂时无法加载 · 重试').height(48).fontColor(GRAY).fontSize(14).onClick(() => this.model.input(this.text, true))
        } else {
          ForEach(this.text.trim() ? this.model.hints : this.model.hot, (word: string, i: number) => {
            Row({ space: 10 }) {
              if (!this.text.trim()) {
                Text(String(i + 1)).width(23).fontWeight(FontWeight.Bold).fontSize(16)
                  .fontColor(i < 3 ? PINK : GRAY)
              }
              Text(word).fontSize(15).fontColor(INK).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text('›').fontColor('#959DAC').fontSize(18)
            }.width('100%').height(46).onClick(() => this.submit(word))
            Divider().color('#F0F1F5')
          })
        }
      }.width('100%')
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
  }
}

@Component
export struct SearchFilters {
  @ObjectLink feed: Feed;
  apply: (filters: Query) => void = () => {};
  private options(items: string[]): SelectOption[] {
    return items.map((label: string): SelectOption => { return { value: label }; });
  }
  private choose(index: number, group: number): void {
    const q = this.feed.filters;
    this.apply(new Query(q.kind, group === 0 ? index : q.order, group === 1 ? index : q.limit,
      group === 2 ? index : q.region));
  }

  build() {
    Column({ space: 6 }) {
      Row() {
        ForEach(TYPES, (label: string, index: number) => {
          Text(label).fontSize(15).height(38).fontWeight(FontWeight.Medium).textAlign(TextAlign.Center)
            .fontColor(this.feed.filters.kind === index ? PINK : INK).layoutWeight(1)
            .onClick(() => { if (index !== this.feed.filters.kind) { this.apply(new Query(index)); } })
        })
      }.width('100%')
      if (this.feed.filters.orders().length) {
        Row({ space: 5 }) {
          Select(this.options(this.feed.filters.orders())).selected(this.feed.filters.order)
            .value(this.feed.filters.orders()[this.feed.filters.order]).height(36).layoutWeight(1)
            .font({ size: 13 }).fontColor(this.feed.filters.order ? PINK : INK)
            .onSelect((index: number) => this.choose(index, 0))
          if (this.feed.filters.kind < 2) {
            Select(this.options(this.feed.filters.kind === 0 ? LENGTH : USERS)).selected(this.feed.filters.limit)
              .value((this.feed.filters.kind === 0 ? LENGTH : USERS)[this.feed.filters.limit])
              .height(36).layoutWeight(1).font({ size: 13 }).fontColor(this.feed.filters.limit ? PINK : INK)
              .onSelect((index: number) => this.choose(index, 1))
          }
          if (!this.feed.filters.kind) {
            Select(this.options(REGIONS)).selected(this.feed.filters.region).value(REGIONS[this.feed.filters.region])
              .height(36).layoutWeight(1).font({ size: 13 }).fontColor(this.feed.filters.region ? PINK : INK)
              .onSelect((index: number) => this.choose(index, 2))
          }
        }.width('100%')
      }
    }.width('100%')
  }
}
