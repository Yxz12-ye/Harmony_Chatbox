import { Markdown } from '@luvi/lv-markdown-in';

@Component
export struct MarkdownView {
  @Prop content: string = '';
  @Prop maxWidth: number = 300;

  build() {
    Column() {
      Markdown({ text: this.content })
        .width('100%')
        .clip(true)
        .constraintSize({ maxWidth: this.maxWidth })
    }
    .width('100%')
    .clip(true)
    .constraintSize({ maxWidth: this.maxWidth })
    .backgroundColor(Color.Transparent)
  }
}
