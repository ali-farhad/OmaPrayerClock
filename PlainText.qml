import QtQuick

// Untrusted or remote text never gets Qt's rich-text AutoText treatment.
Text {
  textFormat: Text.PlainText
}
