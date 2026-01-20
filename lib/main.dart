import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const ChatApp());
}

class ChatApp extends StatelessWidget {
  const ChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'LocalFancyChat',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF111B21),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF202C33),
          elevation: 0,
        ),
        primaryColor: const Color(0xFF00A884),
        colorScheme: ColorScheme.fromSwatch(
          brightness: Brightness.dark,
          accentColor: const Color(0xFF00A884),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

// ---------------------------------------------------------------------------
// MODELS
// ---------------------------------------------------------------------------

class Contact {
  final String name;
  final String ip;

  Contact({required this.name, required this.ip});

  Map<String, dynamic> toJson() => {'name': name, 'ip': ip};

  factory Contact.fromJson(Map<String, dynamic> json) {
    return Contact(name: json['name'], ip: json['ip']);
  }
}

class Message {
  final String text;
  final bool isMe;
  final DateTime timestamp;

  Message({required this.text, required this.isMe, required this.timestamp});

  Map<String, dynamic> toJson() => {
        'text': text,
        'isMe': isMe,
        'timestamp': timestamp.toIso8601String(),
      };

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      text: json['text'],
      isMe: json['isMe'],
      timestamp: DateTime.parse(json['timestamp']),
    );
  }
}

// ---------------------------------------------------------------------------
// DATA LAYER
// ---------------------------------------------------------------------------

class ChatData {
  static const String _contactsKey = 'contacts';
  static const String _messagesPrefix = 'messages_';
  static const String _isUdpKey = 'is_udp';

  static Future<List<Contact>> getContacts() async {
    final prefs = await SharedPreferences.getInstance();
    final String? contactsJson = prefs.getString(_contactsKey);
    if (contactsJson == null) return [];
    List<dynamic> list = json.decode(contactsJson);
    return list.map((e) => Contact.fromJson(e)).toList();
  }

  static Future<void> addContact(Contact contact) async {
    final contacts = await getContacts();
    contacts.add(contact);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _contactsKey, json.encode(contacts.map((e) => e.toJson()).toList()));
  }

  static Future<List<Message>> getMessages(String ip) async {
    final prefs = await SharedPreferences.getInstance();
    final String? msgsJson = prefs.getString('$_messagesPrefix$ip');
    if (msgsJson == null) return [];
    List<dynamic> list = json.decode(msgsJson);
    return list.map((e) => Message.fromJson(e)).toList();
  }

  static Future<void> saveMessage(String ip, Message msg) async {
    final messages = await getMessages(ip);
    messages.add(msg);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_messagesPrefix$ip',
        json.encode(messages.map((e) => e.toJson()).toList()));
  }

  static Future<bool> getIsUdp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_isUdpKey) ?? false; // Default to TCP
  }

  static Future<void> setIsUdp(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isUdpKey, value);
  }
}

// ---------------------------------------------------------------------------
// NETWORK LAYER
// ---------------------------------------------------------------------------

class ChatServer {
  ServerSocket? _tcpServer;
  RawDatagramSocket? _udpServer;
  final Function(String ip, String message) onMessageReceived;

  ChatServer({required this.onMessageReceived});

  Future<void> start() async {
    // Start TCP
    try {
      _tcpServer = await ServerSocket.bind(InternetAddress.anyIPv4, 4000);
      _tcpServer?.listen((Socket socket) {
        socket.listen((List<int> data) {
          final message = utf8.decode(data);
          final ip = socket.remoteAddress.address;
          onMessageReceived(ip, message);
        });
      });
    } catch (e) {
      debugPrint('TCP Bind Error: $e');
    }

    // Start UDP
    try {
      _udpServer = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 4000);
      _udpServer?.listen((RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final datagram = _udpServer?.receive();
          if (datagram != null) {
            final message = utf8.decode(datagram.data);
            final ip = datagram.address.address;
            onMessageReceived(ip, message);
          }
        }
      });
    } catch (e) {
      debugPrint('UDP Bind Error: $e');
    }
  }

  void stop() {
    _tcpServer?.close();
    _udpServer?.close();
  }
}

class ChatClient {
  static Future<void> sendMessage(String ip, String message, {bool isUdp = false}) async {
    if (isUdp) {
      // Send UDP
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.send(utf8.encode(message), InternetAddress(ip), 4000);
      socket.close();
    } else {
      // Send TCP
      try {
        final socket =
            await Socket.connect(ip, 4000, timeout: const Duration(seconds: 2));
        socket.write(message);
        await socket.flush();
        await socket.close();
      } catch (e) {
        throw Exception('Failed to send TCP: $e');
      }
    }
  }
}

// ---------------------------------------------------------------------------
// UI SCREENS
// ---------------------------------------------------------------------------

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Contact> _contacts = [];
  String? _myIp;
  bool _isUdp = false;

  @override
  void initState() {
    super.initState();
    _loadData();
    _startServer();
  }

  Future<void> _loadData() async {
    final contacts = await ChatData.getContacts();
    final info = NetworkInfo();
    final ip = await info.getWifiIP();
    final isUdp = await ChatData.getIsUdp();
    setState(() {
      _contacts = contacts;
      _myIp = ip;
      _isUdp = isUdp;
    });
  }

  Future<void> _toggleProtocol(bool value) async {
    await ChatData.setIsUdp(value);
    setState(() {
      _isUdp = value;
    });
  }

  void _startServer() {
    // Server logic remains same, handled by ChatScreen per contact or globally.
    // Ideally this should be global.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('WhatsApp Local', style: GoogleFonts.outfit()),
        actions: [
          Row(
            children: [
              Text(_isUdp ? 'UDP' : 'TCP', style: const TextStyle(fontWeight: FontWeight.bold)),
              Switch(
                value: _isUdp,
                onChanged: _toggleProtocol,
                activeColor: const Color(0xFF00A884),
              ),
            ],
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                _myIp ?? 'No Wifi',
                style: const TextStyle(fontSize: 12, color: Colors.white54),
              ),
            ),
          )
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF00A884),
        child: const Icon(Icons.message, color: Colors.white),
        onPressed: () => _showAddContactDialog(context),
      ),
      body: _contacts.isEmpty
          ? Center(
              child: Text(
                'No contacts yet.\nTap + to add by IP.',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(color: Colors.white54),
              ),
            )
          : ListView.builder(
              itemCount: _contacts.length,
              itemBuilder: (context, index) {
                final contact = _contacts[index];
                return ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Colors.grey,
                    child: Icon(Icons.person, color: Colors.white),
                  ),
                  title: Text(contact.name,
                      style: GoogleFonts.outfit(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                  subtitle: Text(contact.ip,
                      style: GoogleFonts.outfit(color: Colors.white54)),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(contact: contact),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }

  void _showAddContactDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final ipCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF202C33),
        title: const Text('Add Contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextField(
              controller: ipCtrl,
              decoration: const InputDecoration(labelText: 'IP Address (e.g. 192.168.1.5)'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              if (nameCtrl.text.isNotEmpty && ipCtrl.text.isNotEmpty) {
                await ChatData.addContact(
                    Contact(name: nameCtrl.text, ip: ipCtrl.text));
                if (mounted) {
                  _loadData(); // Refresh list
                  Navigator.pop(context);
                }
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  final Contact contact;

  const ChatScreen({super.key, required this.contact});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  List<Message> _messages = [];
  ChatServer? _server;
  late Timer _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _startListening();
  }

  void _startListening() {
    _server = ChatServer(onMessageReceived: (ip, text) {
      if (ip == widget.contact.ip) {
        final msg = Message(text: text, isMe: false, timestamp: DateTime.now());
        ChatData.saveMessage(widget.contact.ip, msg).then((_) {
          if (mounted) _loadMessages();
        });
      } else {
        // Message from someone else, just save it
        final msg = Message(text: text, isMe: false, timestamp: DateTime.now());
        ChatData.saveMessage(ip, msg);
      }
    });
    _server?.start();
  }

  @override
  void dispose() {
    _server?.stop();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    final msgs = await ChatData.getMessages(widget.contact.ip);
    setState(() {
      _messages = msgs;
    });
    // Scroll to bottom
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final msg = Message(text: text, isMe: true, timestamp: DateTime.now());
    
    // Optimistic UI update
    setState(() {
      _messages.add(msg);
      _controller.clear();
    });
    if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 60,
          duration: const Duration(milliseconds: 300), 
          curve: Curves.easeOut);
    }

    try {
      final isUdp = await ChatData.getIsUdp();
      await ChatClient.sendMessage(widget.contact.ip, text, isUdp: isUdp);
      await ChatData.saveMessage(widget.contact.ip, msg);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error sending: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 30,
        title: Row(
          children: [
            const CircleAvatar(
              radius: 18,
              backgroundColor: Colors.grey,
              child: Icon(Icons.person, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.contact.name, style: const TextStyle(fontSize: 16)),
                Text(widget.contact.ip,
                    style: const TextStyle(fontSize: 12, color: Colors.white54)),
              ],
            ),
          ],
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: NetworkImage("https://user-images.githubusercontent.com/15075759/28719144-86dc0f70-73b1-11e7-911d-60d70fcded21.png"),
            fit: BoxFit.cover,
            opacity: 0.1, // Subtle background
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return Align(
                    alignment:
                        msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.75),
                      decoration: BoxDecoration(
                        color: msg.isMe
                            ? const Color(0xFF005C4B)
                            : const Color(0xFF202C33),
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(12),
                          topRight: const Radius.circular(12),
                          bottomLeft: msg.isMe
                              ? const Radius.circular(12)
                              : Radius.zero,
                          bottomRight: msg.isMe
                              ? Radius.zero
                              : const Radius.circular(12),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(msg.text,
                              style:
                                  GoogleFonts.outfit(color: Colors.white, fontSize: 16)),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat('HH:mm').format(msg.timestamp),
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFF202C33),
                        hintText: 'Message',
                        hintStyle: const TextStyle(color: Colors.white54),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: const Color(0xFF00A884),
                    radius: 24,
                    child: IconButton(
                      icon: const Icon(Icons.send, color: Colors.white),
                      onPressed: _sendMessage,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


