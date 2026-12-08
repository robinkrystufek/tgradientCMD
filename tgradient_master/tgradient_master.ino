#include <Arduino.h>
#include <string.h>

// Biometra T-Gradient keypad injection, active-high 4N25 LED inputs.
// GPIO assignments are from the original deployed sketch. The matrix pairs
// are from the adapted Figure 21 of Kryštůfek (2021); see README.
// D0/D1 are UART; D8–D12 are unused.
// PUSH1 ... PUSH6 = A, B, D, up, right, down.
constexpr uint8_t kButtonPins[] = {2, 3, 4, 5, 6, 7};
constexpr uint8_t kButtonCount = sizeof(kButtonPins) / sizeof(kButtonPins[0]);
constexpr unsigned long kBaudRate = 9600;
constexpr unsigned long kPressMs = 200;
constexpr size_t kBufferSize = 64;

char command[kBufferSize];
size_t commandLength = 0;
bool discardLine = false;

void releaseButtons() {
  for (uint8_t pin : kButtonPins) {
    digitalWrite(pin, LOW);
  }
}

void pressButton(uint8_t index) {
  // Sequential, momentary presses only; never close two matrix paths at once.
  releaseButtons();
  digitalWrite(kButtonPins[index], HIGH);
  delay(kPressMs);
  digitalWrite(kButtonPins[index], LOW);

  // Legacy acknowledgement: a GPIO pulse occurred, not cycler confirmation.
  Serial.print(F("Button "));
  Serial.print(index + 1);
  Serial.println(F(" pushed."));
}

void handleCommand(const char* line, size_t length) {
  if (length == 0) {
    Serial.println(F("Ready."));
    return;
  }

  if (length == 5 && memcmp(line, "PUSH", 4) == 0 &&
      line[4] >= '1' && line[4] < '1' + kButtonCount) {
    pressButton(static_cast<uint8_t>(line[4] - '1'));
    return;
  }

  Serial.print(F("Unknown command: '"));
  Serial.print(line);
  Serial.println(F("', input dropped."));
}

void receiveCommands() {
  while (Serial.available() > 0) {
    const char incoming = static_cast<char>(Serial.read());
    if (incoming == '\n') {
      if (discardLine) {
        Serial.println(F("Invalid or oversized command, input dropped."));
      } else {
        // Accept LF and CRLF, but not embedded CR or other control characters.
        if (commandLength > 0 && command[commandLength - 1] == '\r') {
          --commandLength;
        }
        command[commandLength] = '\0';
        handleCommand(command, commandLength);
      }
      commandLength = 0;
      discardLine = false;
    } else if (!discardLine) {
      if (incoming == '\0' || commandLength >= kBufferSize - 1 ||
          (commandLength > 0 && command[commandLength - 1] == '\r') ||
          (incoming != '\r' && (incoming < ' ' || incoming > '~'))) {
        // Ignore the entire bad frame, including any valid-looking suffix.
        discardLine = true;
      } else {
        command[commandLength++] = incoming;
      }
    }
  }
}

void setup() {
  for (uint8_t pin : kButtonPins) {
    // Preload LOW before setting OUTPUT to avoid a startup key press.
    digitalWrite(pin, LOW);
    pinMode(pin, OUTPUT);
  }
  Serial.begin(kBaudRate);
  Serial.println(F("T-Gradient keypad module ready."));
}

void loop() {
  receiveCommands();
}
