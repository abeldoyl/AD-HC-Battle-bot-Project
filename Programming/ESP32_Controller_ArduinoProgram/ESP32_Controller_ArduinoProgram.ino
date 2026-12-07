#include <Bluepad32.h>
#include <btstack.h>
#include <atomic>

//--------------------------------------------------
// Global Variables
//--------------------------------------------------

ControllerPtr XboxController = nullptr;

const int RobotAddress = 0x80;
const int IdleValue = 128;

const int PIC_RX = 5;
const int PIC_TX = 4;

const int PacketInterval = 10;
const int ReconnectDelay = 50;

unsigned long LastPacketTime = 0;
unsigned long ConnectionTime = 0;

bool ControllerArmed = false;
bool HasControllerData = false;
bool ScanEnabled = false;

const bool DebugEnabled = true;

//--------------------------------------------------
// Bluetooth Connection Variables
//--------------------------------------------------

const int BluetoothMinInterval = 8;
const int BluetoothMaxInterval = 12;
const int BluetoothLatency = 0;
const int BluetoothTimeout = 10;

// Maximum permitted supervision timeout in ms
const int MaximumBluetoothTimeout = 200;

// Bluetooth connection handle
uint16_t BluetoothHandle = 0xFFFF;

// Shared between Bluetooth task and Arduino loop
std::atomic<bool> BluetoothConfigured(false);
std::atomic<bool> BluetoothReady(false);
std::atomic<bool> BluetoothFault(false);

bool MultipleLinks = false;

// Bluetooth callback registrations
static btstack_packet_callback_registration_t BluetoothEvents;

static btstack_context_callback_registration_t BluetoothConfig;

static btstack_context_callback_registration_t BluetoothUpdate;

//--------------------------------------------------
// Setup
//--------------------------------------------------

void setup()
{
    // Computer USB Communication
    Serial.begin(115200);

    // PIC UART Communication
    Serial1.begin(115200, SERIAL_8N1, PIC_RX, PIC_TX);

    // Send initial idle packet
    SendIdlePacket();

    // Bluetooth Communication
    BP32.setup(&ControllerConnected, &ControllerDisconnected);

    // Uncomment if pairing needs to be reset
    // BP32.forgetBluetoothKeys();

    // Wait until Bluetooth configuration is complete
    BP32.enableNewBluetoothConnections(false);
    BP32.enableVirtualDevice(false);

    // Configure Bluetooth on the Bluetooth task
    BluetoothConfig.callback = &ConfigureBluetooth;
    BluetoothConfig.context = nullptr;
    btstack_run_loop_execute_on_main_thread(&BluetoothConfig);

    if (DebugEnabled && Serial)
    {
        Serial.print("Bluepad32 Firmware: ");
        Serial.println(BP32.firmwareVersion());
        Serial.println("Configuring Bluetooth...");
    }
}

//--------------------------------------------------
// Main Loop
//--------------------------------------------------

void loop()
{
    // Enable connections after configuration
    if (BluetoothConfigured.load() &&
        ScanEnabled == false)
    {
        BP32.enableNewBluetoothConnections(true);
        ScanEnabled = true;

        if (DebugEnabled && Serial)
        {
            Serial.println("Waiting for Controller...");
        }
    }

    // Continuously update Bluetooth communication
    bool NewData = BP32.update();

    // Check for Bluetooth connection faults
    if (BluetoothFault.exchange(false))
    {
        ControllerArmed = false;
        HasControllerData = false;

        // Immediately command motors to stop
        SendIdlePacket();
        LastPacketTime = millis();

        // Do not arm using data from before the fault
        NewData = false;
    }

    // Check if a controller is connected
    if (XboxController != nullptr && XboxController->isConnected() && BluetoothReady.load())
    {
        // Check for valid controller data
        if (NewData && XboxController->hasData() && XboxController->isGamepad())
        {
            HasControllerData = true;
        }
    }

    else
    {
        ControllerArmed = false;
        HasControllerData = false;
    }

    // UART transmission timer
    if (millis() - LastPacketTime >= PacketInterval)
    {
        LastPacketTime = millis();

        // Check whether controller is ready
        if (XboxController != nullptr && XboxController->isConnected() && XboxController->isGamepad() && BluetoothReady.load() && HasControllerData && millis() - ConnectionTime >= ReconnectDelay)
        {
            ReadController();
        }
        else
        {
            // No valid controller connection
            SendIdlePacket();
        }
    }

    delay(1);
}

//--------------------------------------------------
// Configure Bluetooth Connection
//--------------------------------------------------

void ConfigureBluetooth(void* Context)
{
    // Register Bluetooth event handler
    BluetoothEvents.callback = &BluetoothEventHandler;

    hci_add_event_handler(&BluetoothEvents);

    // Configure initial connection parameters
    gap_set_connection_parameters(
        96,                     // Scan interval
        48,                     // Scan window
        BluetoothMinInterval,   // 10 ms
        BluetoothMaxInterval,   // 15 ms
        BluetoothLatency,       // No skipped events
        BluetoothTimeout,       // 100 ms timeout
        0,                      // Minimum event length
        0                       // Maximum event length
    );

    BluetoothConfigured.store(true);
}

//--------------------------------------------------
// Bluetooth Connection Complete
//--------------------------------------------------

void BluetoothConnectionComplete(uint16_t Handle, uint16_t Timeout)
{
    // Ignore duplicate connection events
    if (BluetoothHandle == Handle)
    {
        return;
    }

    // This program supports one Bluetooth controller
    if (BluetoothHandle != 0xFFFF)
    {
        MultipleLinks = true;
        BluetoothReady.store(false);
        BluetoothFault.store(true);
        Serial.println("Multiple BLE Links Detected!");
        Serial.println("Restart ESP32 with one controller.");
        return;
    }

    BluetoothHandle = Handle;
    BluetoothReady.store(false);
    BluetoothFault.store(true);
    int TimeoutMS = Timeout * 10;

    // Check actual initial supervision timeout
    if (TimeoutMS >= 100 && TimeoutMS <= MaximumBluetoothTimeout && MultipleLinks == false)
    {
        BluetoothReady.store(true);
    }

    if (DebugEnabled && Serial)
    {
        Serial.printf("Bluetooth Handle: 0x%04X\n", BluetoothHandle);
        Serial.printf("Initial BLE Timeout: %d ms\n",TimeoutMS);
    }
}

//--------------------------------------------------
// Bluetooth Event Handler
//--------------------------------------------------

void BluetoothEventHandler(uint8_t PacketType, uint16_t Channel, uint8_t* Packet, uint16_t Size)
{
    if (PacketType != HCI_EVENT_PACKET || Size < 3)
    {
        return;
    }

    //--------------------------------------------------
    // BLE Connection Events
    //--------------------------------------------------

    if (Packet[0] == HCI_EVENT_LE_META)
    {
        // Standard BLE Connection Complete
        if (Packet[2] == 0x01 && Size >= 21)
        {
            // Successful connection in central role
            if (Packet[3] == 0 && Packet[6] == 0)
            {
                uint16_t Handle =
                    little_endian_read_16(Packet, 4);

                uint16_t Timeout =
                    little_endian_read_16(Packet, 18);

                BluetoothConnectionComplete(
                    Handle, Timeout
                );
            }
        }

        // Enhanced BLE Connection Complete
        else if (Packet[2] == 0x0A && Size >= 33)
        {
            if (Packet[3] == 0 && Packet[6] == 0)
            {
                uint16_t Handle =little_endian_read_16(Packet, 4);
                uint16_t Timeout = little_endian_read_16(Packet, 30);
                BluetoothConnectionComplete( Handle, Timeout);
            }
        }

        //--------------------------------------------------
        // BLE Connection Parameter Update
        //--------------------------------------------------

        else if (Packet[2] == 0x03 && Size >= 12)
        {
            uint16_t Handle = little_endian_read_16(Packet, 4);

            // Ignore unrelated connections
            if (Handle != BluetoothHandle)
            {
                return;
            }

            // Check if update was successful
            if (Packet[3] == 0)
            {
                uint16_t Interval = little_endian_read_16(Packet, 6);
                uint16_t Latency = little_endian_read_16(Packet, 8);
                uint16_t Timeout = little_endian_read_16(Packet, 10);
                int TimeoutMS = Timeout * 10;

                // Only permit an acceptable timeout
                if (TimeoutMS >= 100 && TimeoutMS <= MaximumBluetoothTimeout && MultipleLinks == false)
                {
                    BluetoothReady.store(true);
                }
                else
                {
                    BluetoothReady.store(false);
                    BluetoothFault.store(true);
                }

                if (DebugEnabled && Serial)
                {
                    Serial.printf("Actual BLE Interval: %.2f ms\n", Interval * 1.25);
                    Serial.printf("Actual BLE Latency: %u\n", Latency);
                    Serial.printf("Actual BLE Timeout: %d ms\n", TimeoutMS);

                    if (BluetoothReady.load())
                    {
                        Serial.println("Bluetooth Timeout Accepted!");
                    }
                    else
                    {
                        Serial.println("Bluetooth Timeout Too Long!");
                        Serial.println("Motor Control Disabled!");
                    }
                }
            }
            else
            {
                BluetoothReady.store(false);
                BluetoothFault.store(true);

                if (DebugEnabled && Serial)
                {
                    Serial.printf("BLE Update Failed: %u\n", Packet[3]);
                }
            }
        }
    }

    //--------------------------------------------------
    // GAP Connection Complete
    // Support newer BTstack versions
    //--------------------------------------------------
    #if defined(HCI_EVENT_META_GAP) && \ 
    defined(GAP_SUBEVENT_LE_CONNECTION_COMPLETE)

    else if (Packet[0] == HCI_EVENT_META_GAP && Packet[2] == GAP_SUBEVENT_LE_CONNECTION_COMPLETE && Size >= 33)
    {
        if (Packet[3] == 0 && Packet[6] == 0)
        {
            uint16_t Handle = little_endian_read_16(Packet, 4);
            uint16_t Timeout =little_endian_read_16(Packet, 30);
            BluetoothConnectionComplete(Handle, Timeout);
        }
    }
    #endif

//--------------------------------------------------
// Bluetooth Disconnection Event
//--------------------------------------------------
else if (Packet[0] == HCI_EVENT_DISCONNECTION_COMPLETE && Size >= 6)
{
    uint16_t Handle = little_endian_read_16(Packet, 3);

        if (Packet[2] == 0 &&
            Handle == BluetoothHandle)
        {
            // Immediately disable movement commands
            BluetoothReady.store(false);
            BluetoothFault.store(true);
            BluetoothHandle = 0xFFFF;

            if (DebugEnabled && Serial)
            {
                Serial.println("Bluetooth Link Lost!");
                Serial.printf("Disconnect Reason: 0x%02X\n", Packet[5]);
            }
        }
    }
}

//--------------------------------------------------
// Update Active Bluetooth Connection
//--------------------------------------------------

void UpdateBluetoothConnection(void* Context)
{
    if (BluetoothHandle == 0xFFFF ||
        MultipleLinks)
    {
        BluetoothReady.store(false);
        BluetoothFault.store(true);

        Serial.println("Invalid Bluetooth Connection!");

        return;
    }

    // Request shorter active connection timeout
    int Result = gap_update_connection_parameters(
        BluetoothHandle,
        BluetoothMinInterval,
        BluetoothMaxInterval,
        BluetoothLatency,
        BluetoothTimeout
    );

    if (Result != 0)
    {
        BluetoothReady.store(false);
        BluetoothFault.store(true);
    }

    if (DebugEnabled && Serial)
    {
        Serial.printf(
            "Bluetooth Update Result: %d\n",
            Result
        );
    }
}

//--------------------------------------------------
// Controller Connected
//--------------------------------------------------

void ControllerConnected(ControllerPtr Controller)
{
    if (XboxController == nullptr)
    {
        XboxController = Controller;
        ControllerArmed = false;
        HasControllerData = false;
        ConnectionTime = millis();

        // Keep motors stopped during connection
        SendIdlePacket();

        // Update active Bluetooth connection
        BluetoothUpdate.callback = &UpdateBluetoothConnection;
        BluetoothUpdate.context = nullptr;
        btstack_run_loop_execute_on_main_thread(&BluetoothUpdate);

        if (DebugEnabled && Serial)
        {
            Serial.println("Bluetooth Device Connected!");
            Serial.print("Controller Model: ");
            Serial.println(Controller->getModelName());

            ControllerProperties Properties = Controller->getProperties();

            Serial.printf("Vendor ID: 0x%04X\n", Properties.vendor_id);
            Serial.printf("Product ID: 0x%04X\n", Properties.product_id);
        }
    }
}

//--------------------------------------------------
// Controller Disconnected
//--------------------------------------------------

void ControllerDisconnected(ControllerPtr Controller)
{
    if (XboxController == Controller)
    {
        // Immediately disable controller movement
        ControllerArmed = false;
        HasControllerData = false;

        XboxController = nullptr;

        // Immediately send idle packet
        SendIdlePacket();

        LastPacketTime = millis();

        if (DebugEnabled && Serial)
        {
            Serial.println("Controller Disconnected!");
            Serial.println("Idle Packet Sent!");
            Serial.println("Waiting for Controller...");
        }
    }
}

//--------------------------------------------------
// Read Controller
//--------------------------------------------------

void ReadController()
{
    // Verify Bluetooth connection before reading
    if (XboxController == nullptr ||
        XboxController->isConnected() == false ||
        BluetoothReady.load() == false)
    {
        ControllerArmed = false;
        HasControllerData = false;
        SendIdlePacket();
        return;
    }

    // Read latest joystick positions
    int LeftX = XboxController->axisX();
    int LeftY = XboxController->axisY();
    int RightY = XboxController->axisRY();

    // Convert joystick values to 0-255
    int LeftUD = constrain(128 - LeftY / 4, 0, 255);
    int LeftLR = constrain(128 + LeftX / 4, 0, 255);
    int RightUD = constrain(128 - RightY / 4, 0, 255);

    // B Button Software Stop
    if (XboxController->b())
    {
        ControllerArmed = false;
        SendIdlePacket();
        return;
    }

    // Require centered joysticks before arming
    if (ControllerArmed == false)
    {
        if (LeftUD >= 120 && LeftUD <= 136 && RightUD >= 120 && RightUD <= 136)
        {
            ControllerArmed = true;

            if (DebugEnabled && Serial)
            {
                Serial.println("Controller Armed!");
            }
        }
        else
        {
            SendIdlePacket();
            return;
        }
    }

    // Check Bluetooth status before transmitting
    if (BluetoothReady.load() == false || BluetoothFault.load())
    {
        ControllerArmed = false;
        SendIdlePacket();
        return;
    }

    // Send controller data to PIC
    SendPacket(LeftUD, LeftLR, RightUD);
}

//--------------------------------------------------
// Send Idle Packet
//--------------------------------------------------

void SendIdlePacket()
{
    SendPacket(IdleValue, IdleValue, IdleValue);
}

//--------------------------------------------------
// Send UART Packet
//--------------------------------------------------

void SendPacket(int LeftUD, int LeftLR, int RightUD)
{
    // Create six-byte UART packet
    uint8_t Packet[6];

    Packet[0] = 0x24;
    Packet[1] = RobotAddress;
    Packet[2] = 0x4A;
    Packet[3] = LeftUD;
    Packet[4] = LeftLR;
    Packet[5] = RightUD;

    // Transmit packet to PIC
    Serial1.write(Packet, 6);
}