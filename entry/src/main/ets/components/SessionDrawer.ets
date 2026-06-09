import { Session } from '../model/SessionModel';
import { promptAction } from '@kit.ArkUI';

@Component
export struct SessionDrawer {
  @Prop sessions: Session[] = [];
  @Prop currentSessionId: string = '';
  @Link drawerOpen: boolean;
  onSelectSession?: (session: Session) => void;
  onNewSession?: () => void;
  onDeleteSession?: (session: Session) => void;
  onRenameSession?: (session: Session) => void;
  onRegenerateTitle?: (session: Session) => void;

  build() {
    Stack() {
      // Dark overlay (visible when drawer is open)
      Column() {
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#00000050')
      .visibility(this.drawerOpen ? Visibility.Visible : Visibility.Hidden)
      .opacity(this.drawerOpen ? 1 : 0)
      .animation({ duration: 200, curve: Curve.EaseOut })
      .onClick(() => {
        this.closeDrawer();
      })

      // Drawer panel
      Column() {
        // Header
        Row() {
          Text('会话列表')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1A1A1A')

          Blank()

          Button() {
            Text('+')
              .fontSize(22)
              .fontColor('#1976D2')
              .fontWeight(FontWeight.Bold)
          }
          .width(36)
          .height(36)
          .backgroundColor('#E3F2FD')
          .borderRadius(18)
          .onClick(() => {
            if (this.onNewSession) {
              this.onNewSession();
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })

        Divider()
          .height(1)
          .color('#E0E0E0')

        // Session list
        if (this.sessions.length === 0) {
          Column() {
            Text('暂无会话')
              .fontSize(14)
              .fontColor('#999999')
              .margin({ top: 40 })
          }
          .width('100%')
          .layoutWeight(1)
        } else {
          List({ space: 4 }) {
            ForEach(this.sessions, (session: Session, index: number) => {
              ListItem() {
                this.sessionItem(session)
              }
              .width('100%')
            }, (session: Session) => session.id)
          }
          .width('100%')
          .layoutWeight(1)
          .divider({ strokeWidth: 0.5, color: '#E8E8E8' })
        }
      }
      .width('80%')
      .height('100%')
      .backgroundColor('#FFFFFF')
      .shadow({ radius: 8, color: '#00000020', offsetX: 2 })
      .position({ x: 0, y: 0 })
      .translate({ x: this.drawerOpen ? 0 : '-100%' })
      .animation({ duration: 250, curve: Curve.EaseOut })
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
    .zIndex(100)
    .hitTestBehavior(this.drawerOpen ? HitTestMode.Default : HitTestMode.None)
  }

  private closeDrawer(): void {
    this.drawerOpen = false;
  }

  @Builder
  sessionItem(session: Session) {
    Row() {
      Column() {
        Text(session.name)
          .fontSize(15)
          .fontColor(this.currentSessionId === session.id ? '#1976D2' : '#333333')
          .fontWeight(this.currentSessionId === session.id ? FontWeight.Medium : FontWeight.Normal)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.formatDate(session.createdAt))
          .fontSize(11)
          .fontColor('#999999')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.currentSessionId === session.id) {
        Circle()
          .width(8)
          .height(8)
          .fill('#1976D2')
          .margin({ right: 8 })
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.currentSessionId === session.id ? '#E3F2FD' : Color.Transparent)
    .borderRadius(8)
    .onClick(() => {
      if (this.onSelectSession) {
        this.onSelectSession(session);
      }
    })
    .gesture(
      LongPressGesture()
        .onAction(() => {
          this.showSessionActions(session);
        })
    )
  }

  private showSessionActions(session: Session): void {
    promptAction.showActionMenu({
      title: session.name,
      buttons: [
        { text: '重命名会话', color: '#333333' },
        { text: 'AI 重新生成标题', color: '#1976D2' },
        { text: '删除会话', color: '#D32F2F' }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        if (this.onRenameSession) {
          this.onRenameSession(session);
        }
      } else if (res.index === 1) {
        if (this.onRegenerateTitle) {
          this.onRegenerateTitle(session);
        }
      } else if (res.index === 2) {
        if (this.onDeleteSession) {
          this.onDeleteSession(session);
        }
      }
    });
  }

  private formatDate(timestamp: number): string {
    let date = new Date(timestamp);
    let month = (date.getMonth() + 1).toString();
    let day = date.getDate().toString();
    let hours = date.getHours().toString().padStart(2, '0');
    let minutes = date.getMinutes().toString().padStart(2, '0');
    return month + '/' + day + ' ' + hours + ':' + minutes;
  }
}
