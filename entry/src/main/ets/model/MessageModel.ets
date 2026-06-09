import { relationalStore } from '@kit.ArkData';

export class Message {
  id: string;
  sessionId: string;
  role: string;
  content: string;
  timestamp: number;
  isFinished: boolean;

  constructor(id: string, sessionId: string, role: string, content: string,
    timestamp: number = Date.now(), isFinished: boolean = false) {
    this.id = id;
    this.sessionId = sessionId;
    this.role = role;
    this.content = content;
    this.timestamp = timestamp;
    this.isFinished = isFinished;
  }

  toValuesBucket(): relationalStore.ValuesBucket {
    return {
      'id': this.id,
      'session_id': this.sessionId,
      'role': this.role,
      'content': this.content,
      'timestamp': this.timestamp,
      'is_finished': this.isFinished ? 1 : 0
    };
  }

  clone(): Message {
    return new Message(this.id, this.sessionId, this.role, this.content,
      this.timestamp, this.isFinished);
  }
}
