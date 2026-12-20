// アプリを閉じているときに届いた通知を表示する（Web版・ホーム画面に追加したiPhone）。
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyDebpoyI28qKLczuP2FH74BrBVZUbKyddA',
  authDomain: 'group-wakeup.firebaseapp.com',
  projectId: 'group-wakeup',
  storageBucket: 'group-wakeup.firebasestorage.app',
  messagingSenderId: '321790594846',
  appId: '1:321790594846:web:a9c9b14fe2f716e34fc30f',
});

// 通知の表示はサーバーが送る内容（webpush.notification）どおりに、ブラウザが自動で行う。
firebase.messaging();

// 通知を押したら、アプリを開く（開いていれば前に出す）
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
      for (const c of list) {
        if ('focus' in c) return c.focus();
      }
      return clients.openWindow('/');
    }),
  );
});
