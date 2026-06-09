import { relationalStore } from '@kit.ArkData';
import { preferences } from '@kit.ArkData';
import { Message } from '../model/MessageModel';
import { Session } from '../model/SessionModel';
import { AppConstants } from '../constants/AppConstants';

const SQL_CREATE_SESSIONS = `CREATE TABLE IF NOT EXISTS sessions (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  system_prompt TEXT DEFAULT '',
  use_global_prompt INTEGER DEFAULT 1,
  title_generated INTEGER DEFAULT 0
)`;

const SQL_CREATE_MESSAGES = `CREATE TABLE IF NOT EXISTS messages (
  id TEXT PRIMARY KEY,
  session_id TEXT NOT NULL,
  role TEXT NOT NULL,
  content TEXT NOT NULL,
  timestamp INTEGER NOT NULL,
  is_finished INTEGER DEFAULT 0
)`;

export class StorageService {
  private static store: relationalStore.RdbStore | null = null;
  private static prefs: preferences.Preferences | null = null;
  private static initialized: boolean = false;

  static async init(context: Context): Promise<void> {
    if (StorageService.initialized) {
      return;
    }
    try {
      let rdbConfig: relationalStore.StoreConfig = {
        name: AppConstants.STORE_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      StorageService.store = await relationalStore.getRdbStore(context, rdbConfig);
      await StorageService.store.executeSql(SQL_CREATE_SESSIONS);
      await StorageService.store.executeSql(SQL_CREATE_MESSAGES);
      await StorageService.ensureSessionColumns();

      StorageService.prefs = await preferences.getPreferences(context, AppConstants.PREFERENCES_NAME);

      StorageService.initialized = true;
    } catch (err) {
      console.error('StorageService init failed: ' + JSON.stringify(err));
    }
  }

  // ===== SESSIONS =====

  private static async ensureSessionColumns(): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      await StorageService.store.executeSql(
        `ALTER TABLE sessions ADD COLUMN title_generated INTEGER DEFAULT 0`
      );
    } catch (err) {
      // Ignore duplicate-column errors during upgrade.
    }
  }

  private static readSessionFromResultSet(resultSet: relationalStore.ResultSet): Session {
    let id: string = resultSet.getString(resultSet.getColumnIndex('id'));
    let name: string = resultSet.getString(resultSet.getColumnIndex('name'));
    let createdAt: number = resultSet.getLong(resultSet.getColumnIndex('created_at'));
    let systemPrompt: string = resultSet.getString(resultSet.getColumnIndex('system_prompt'));
    let useGlobalPrompt: number = resultSet.getLong(resultSet.getColumnIndex('use_global_prompt'));
    let titleGeneratedIndex = resultSet.getColumnIndex('title_generated');
    let titleGenerated: boolean = titleGeneratedIndex >= 0 ?
      resultSet.getLong(titleGeneratedIndex) === 1 : false;
    return new Session(id, name, createdAt, systemPrompt, useGlobalPrompt === 1, titleGenerated);
  }

  private static readMessageFromResultSet(resultSet: relationalStore.ResultSet): Message {
    let id: string = resultSet.getString(resultSet.getColumnIndex('id'));
    let sessionId: string = resultSet.getString(resultSet.getColumnIndex('session_id'));
    let role: string = resultSet.getString(resultSet.getColumnIndex('role'));
    let content: string = resultSet.getString(resultSet.getColumnIndex('content'));
    let timestamp: number = resultSet.getLong(resultSet.getColumnIndex('timestamp'));
    let isFinished: number = resultSet.getLong(resultSet.getColumnIndex('is_finished'));
    return new Message(id, sessionId, role, content, timestamp, isFinished === 1);
  }

  static async insertSession(session: Session): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      await StorageService.store.insert('sessions', session.toValuesBucket());
    } catch (err) {
      console.error('insertSession failed: ' + JSON.stringify(err));
    }
  }

  static async updateSession(session: Session): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('sessions');
      predicates.equalTo('id', session.id);
      await StorageService.store.update(session.toValuesBucket(), predicates);
    } catch (err) {
      console.error('updateSession failed: ' + JSON.stringify(err));
    }
  }

  static async deleteSession(sessionId: string): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      let msgPredicates = new relationalStore.RdbPredicates('messages');
      msgPredicates.equalTo('session_id', sessionId);
      await StorageService.store.delete(msgPredicates);

      let sesPredicates = new relationalStore.RdbPredicates('sessions');
      sesPredicates.equalTo('id', sessionId);
      await StorageService.store.delete(sesPredicates);
    } catch (err) {
      console.error('deleteSession failed: ' + JSON.stringify(err));
    }
  }

  static async getAllSessions(): Promise<Session[]> {
    if (!StorageService.store) {
      return [];
    }
    try {
      let predicates = new relationalStore.RdbPredicates('sessions');
      predicates.orderByDesc('created_at');
      let resultSet = await StorageService.store.query(predicates);
      let sessions: Session[] = [];
      while (resultSet.goToNextRow()) {
        sessions.push(StorageService.readSessionFromResultSet(resultSet));
      }
      resultSet.close();
      return sessions;
    } catch (err) {
      console.error('getAllSessions failed: ' + JSON.stringify(err));
      return [];
    }
  }

  static async getSessionById(sessionId: string): Promise<Session | null> {
    if (!StorageService.store) {
      return null;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('sessions');
      predicates.equalTo('id', sessionId);
      let resultSet = await StorageService.store.query(predicates);
      if (resultSet.goToFirstRow()) {
        let session = StorageService.readSessionFromResultSet(resultSet);
        resultSet.close();
        return session;
      }
      resultSet.close();
      return null;
    } catch (err) {
      console.error('getSessionById failed: ' + JSON.stringify(err));
      return null;
    }
  }

  // ===== MESSAGES =====

  static async insertMessage(message: Message): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      await StorageService.store.insert('messages', message.toValuesBucket());
    } catch (err) {
      console.error('insertMessage failed: ' + JSON.stringify(err));
    }
  }

  static async updateMessage(message: Message): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('messages');
      predicates.equalTo('id', message.id);
      await StorageService.store.update(message.toValuesBucket(), predicates);
    } catch (err) {
      console.error('updateMessage failed: ' + JSON.stringify(err));
    }
  }

  static async deleteMessage(messageId: string): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('messages');
      predicates.equalTo('id', messageId);
      await StorageService.store.delete(predicates);
    } catch (err) {
      console.error('deleteMessage failed: ' + JSON.stringify(err));
    }
  }

  static async deleteMessagesAfter(messageId: string, sessionId: string): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      let msgTimestamp: number = 0;
      let predicates = new relationalStore.RdbPredicates('messages');
      predicates.equalTo('id', messageId);
      let rs = await StorageService.store.query(predicates);
      if (rs.goToFirstRow()) {
        msgTimestamp = rs.getLong(rs.getColumnIndex('timestamp'));
      }
      rs.close();

      let delPredicates = new relationalStore.RdbPredicates('messages');
      delPredicates.equalTo('session_id', sessionId);
      delPredicates.greaterThanOrEqualTo('timestamp', msgTimestamp);
      await StorageService.store.delete(delPredicates);
    } catch (err) {
      console.error('deleteMessagesAfter failed: ' + JSON.stringify(err));
    }
  }

  static async getMessagesBySession(sessionId: string): Promise<Message[]> {
    if (!StorageService.store) {
      return [];
    }
    try {
      let predicates = new relationalStore.RdbPredicates('messages');
      predicates.equalTo('session_id', sessionId);
      predicates.orderByAsc('timestamp');
      let resultSet = await StorageService.store.query(predicates);
      let messages: Message[] = [];
      while (resultSet.goToNextRow()) {
        messages.push(StorageService.readMessageFromResultSet(resultSet));
      }
      resultSet.close();
      return messages;
    } catch (err) {
      console.error('getMessagesBySession failed: ' + JSON.stringify(err));
      return [];
    }
  }

  static async getMessagesUpTo(messageId: string, sessionId: string): Promise<Message[]> {
    if (!StorageService.store) {
      return [];
    }
    try {
      let msgTimestamp: number = 0;
      let pred = new relationalStore.RdbPredicates('messages');
      pred.equalTo('id', messageId);
      let rs = await StorageService.store.query(pred);
      if (rs.goToFirstRow()) {
        msgTimestamp = rs.getLong(rs.getColumnIndex('timestamp'));
      }
      rs.close();

      let predicates = new relationalStore.RdbPredicates('messages');
      predicates.equalTo('session_id', sessionId);
      predicates.lessThanOrEqualTo('timestamp', msgTimestamp);
      predicates.orderByAsc('timestamp');
      let resultSet = await StorageService.store.query(predicates);
      let messages: Message[] = [];
      while (resultSet.goToNextRow()) {
        messages.push(StorageService.readMessageFromResultSet(resultSet));
      }
      resultSet.close();
      return messages;
    } catch (err) {
      console.error('getMessagesUpTo failed: ' + JSON.stringify(err));
      return [];
    }
  }

  static async deleteAllMessagesInSession(sessionId: string): Promise<void> {
    if (!StorageService.store) {
      return;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('messages');
      predicates.equalTo('session_id', sessionId);
      await StorageService.store.delete(predicates);
    } catch (err) {
      console.error('deleteAllMessagesInSession failed: ' + JSON.stringify(err));
    }
  }

  // ===== SETTINGS (Preferences) =====

  static async getApiKey(): Promise<string> {
    if (!StorageService.prefs) {
      return '';
    }
    return await StorageService.prefs.get('api_key', '') as string;
  }

  static async setApiKey(key: string): Promise<void> {
    if (!StorageService.prefs) {
      return;
    }
    await StorageService.prefs.put('api_key', key);
    await StorageService.prefs.flush();
  }

  static async getBaseUrl(): Promise<string> {
    if (!StorageService.prefs) {
      return AppConstants.DEFAULT_BASE_URL;
    }
    return await StorageService.prefs.get('base_url', AppConstants.DEFAULT_BASE_URL) as string;
  }

  static async setBaseUrl(url: string): Promise<void> {
    if (!StorageService.prefs) {
      return;
    }
    await StorageService.prefs.put('base_url', url);
    await StorageService.prefs.flush();
  }

  static async getModel(): Promise<string> {
    if (!StorageService.prefs) {
      return AppConstants.DEFAULT_MODEL;
    }
    return await StorageService.prefs.get('model', AppConstants.DEFAULT_MODEL) as string;
  }

  static async setModel(model: string): Promise<void> {
    if (!StorageService.prefs) {
      return;
    }
    await StorageService.prefs.put('model', model);
    await StorageService.prefs.flush();
  }

  static async getGlobalSystemPrompt(): Promise<string> {
    if (!StorageService.prefs) {
      return '';
    }
    return await StorageService.prefs.get('global_system_prompt', '') as string;
  }

  static async setGlobalSystemPrompt(prompt: string): Promise<void> {
    if (!StorageService.prefs) {
      return;
    }
    await StorageService.prefs.put('global_system_prompt', prompt);
    await StorageService.prefs.flush();
  }
}
