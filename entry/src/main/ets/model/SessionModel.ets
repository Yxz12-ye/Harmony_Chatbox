import { relationalStore } from '@kit.ArkData';

export class Session {
  id: string;
  name: string;
  createdAt: number;
  customSystemPrompt: string;
  useGlobalSystemPrompt: boolean;
  titleGenerated: boolean;

  constructor(id: string, name: string, createdAt: number = Date.now(),
    customSystemPrompt: string = '', useGlobalSystemPrompt: boolean = true,
    titleGenerated: boolean = false) {
    this.id = id;
    this.name = name;
    this.createdAt = createdAt;
    this.customSystemPrompt = customSystemPrompt;
    this.useGlobalSystemPrompt = useGlobalSystemPrompt;
    this.titleGenerated = titleGenerated;
  }

  toValuesBucket(): relationalStore.ValuesBucket {
    return {
      'id': this.id,
      'name': this.name,
      'created_at': this.createdAt,
      'system_prompt': this.customSystemPrompt,
      'use_global_prompt': this.useGlobalSystemPrompt ? 1 : 0,
      'title_generated': this.titleGenerated ? 1 : 0
    };
  }

  clone(): Session {
    return new Session(
      this.id,
      this.name,
      this.createdAt,
      this.customSystemPrompt,
      this.useGlobalSystemPrompt,
      this.titleGenerated
    );
  }
}
