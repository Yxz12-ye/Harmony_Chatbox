import { Message } from '../model/MessageModel';
import { promptAction } from '@kit.ArkUI';
import { MarkdownView } from './MarkdownView';

@Component
export struct MessageBubble {
  @Prop messageId: string = '';
  @Prop role: string = '';
  @Prop content: string = '';
  @Prop timestamp: number = 0;
  @Prop isFinished: boolean = false;
  @Prop maxWidth: number = 280;
  onFork?: () => void;
  onDelete?: () => void;
  onDeleteFromHere?: () => void;
  onEdit?: () => void;

  private showActionSheet(): void {
    let isUser = this.role === 'user';
    if (isUser) {
      promptAction.showActionMenu({
        title: '消息操作',
        buttons: [
          { text: '编辑消息', color: '#333333' },
          { text: '从此处 Fork', color: '#333333' },
          { text: '删除此条', color: '#D32F2F' },
          { text: '从此处删除之后', color: '#D32F2F' }
        ]
      }).then((res: promptAction.ActionMenuSuccessResponse) => {
        if (res.index === 0) {
          if (this.onEdit) { this.onEdit(); }
        } else if (res.index === 1) {
          if (this.onFork) { this.onFork(); }
        } else if (res.index === 2) {
          if (this.onDelete) { this.onDelete(); }
        } else if (res.index === 3) {
          if (this.onDeleteFromHere) { this.onDeleteFromHere(); }
        }
      });
    } else {
      promptAction.showActionMenu({
        title: '消息操作',
        buttons: [
          { text: '从此处 Fork', color: '#333333' },
          { text: '删除此条', color: '#D32F2F' },
          { text: '从此处删除之后', color: '#D32F2F' }
        ]
      }).then((res: promptAction.ActionMenuSuccessResponse) => {
        if (res.index === 0) {
          if (this.onFork) { this.onFork(); }
        } else if (res.index === 1) {
          if (this.onDelete) { this.onDelete(); }
        } else if (res.index === 2) {
          if (this.onDeleteFromHere) { this.onDeleteFromHere(); }
        }
      });
    }
  }

  build() {
    Row() {
      if (this.role === 'assistant' || this.role === 'system') {
        // AI avatar
        Column() {
          Text('AI')
            .fontSize(12)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor('#7C4DFF')
        .justifyContent(FlexAlign.Center)
        .margin({ top: 4 });

        Column() {
          if (this.isFinished) {
            MarkdownView({ content: this.content, maxWidth: this.maxWidth - 60 })
          } else {
            Text(this.content)
              .fontSize(15)
              .fontColor('#1A1A1A')
              .lineHeight(22)
              .wordBreak(WordBreak.BREAK_ALL)
              .width('100%')
              .clip(true)
              .constraintSize({ maxWidth: this.maxWidth - 60 })
          }

          Text(this.formatTime(this.timestamp))
            .fontSize(10)
            .fontColor('#999999')
            .margin({ top: 4 })
        }
        .padding(12)
        .backgroundColor('#F5F5F5')
        .borderRadius({ topLeft: 4, topRight: 12, bottomLeft: 12, bottomRight: 12 })
        .clip(true)
        .constraintSize({ maxWidth: this.maxWidth - 44 })
        .shadow({ radius: 2, color: '#00000010', offsetY: 1 })
      }

      Blank()

      if (this.role === 'user') {
        // User message
        Column() {
          Text(this.content)
            .fontSize(15)
            .fontColor('#FFFFFF')
            .lineHeight(22)
            .wordBreak(WordBreak.BREAK_ALL)
            .width('100%')
            .clip(true)
            .constraintSize({ maxWidth: this.maxWidth - 60 })

          Text(this.formatTime(this.timestamp))
            .fontSize(10)
            .fontColor('#90CAF9')
            .margin({ top: 4 })
        }
        .padding(12)
        .backgroundColor('#1976D2')
        .borderRadius({ topLeft: 12, topRight: 4, bottomLeft: 12, bottomRight: 12 })
        .clip(true)
        .constraintSize({ maxWidth: this.maxWidth - 44 })
        .shadow({ radius: 3, color: '#1976D230', offsetY: 2 })

        Column() {
          Text('U')
            .fontSize(12)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor('#1976D2')
        .justifyContent(FlexAlign.Center)
        .margin({ top: 4 })
      }
    }
    .width('100%')
    .justifyContent(this.role === 'user' ? FlexAlign.End : FlexAlign.Start)
    .padding({ left: 12, right: 12, top: 4, bottom: 4 })
    .gesture(
      LongPressGesture()
        .onAction(() => {
          this.showActionSheet();
        })
    )
    .onClick(() => {
      this.showActionSheet();
    })
  }

  private formatTime(timestamp: number): string {
    let date = new Date(timestamp);
    let hours = date.getHours().toString().padStart(2, '0');
    let minutes = date.getMinutes().toString().padStart(2, '0');
    return hours + ':' + minutes;
  }
}
