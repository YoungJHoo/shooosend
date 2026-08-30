import 'package:flutter/material.dart';
import 'package:localsend_app/model/persistence/chat_message.dart';

/// A single calendar day entry.
class _DayInfo {
  final DateTime date;
  final bool inMonth;
  final bool hasMessages;
  final bool isToday;
  final bool selected;

  const _DayInfo({
    required this.date,
    required this.inMonth,
    required this.hasMessages,
    required this.isToday,
    required this.selected,
  });
}

/// The "按日期查找聊天记录" page, mimicking WeChat's chat history search by
/// date. Dates that contain file transfer / message records are marked.
class DateSearchPage extends StatefulWidget {
  final String chatId;
  final List<ChatMessage> messages;

  const DateSearchPage({required this.chatId, required this.messages, super.key});

  @override
  State<DateSearchPage> createState() => _DateSearchPageState();
}

class _DateSearchPageState extends State<DateSearchPage> {
  late DateTime _currentMonth;
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    _currentMonth = DateTime(DateTime.now().year, DateTime.now().month);
  }

  Map<String, List<ChatMessage>> get _messagesByDate {
    final map = <String, List<ChatMessage>>{};
    for (final message in widget.messages) {
      final date = DateTime.fromMillisecondsSinceEpoch(message.timestamp);
      final key = _dateKey(date);
      (map[key] ??= []).add(message);
    }
    return map;
  }

  String _dateKey(DateTime date) => '${date.year}-${date.month}-${date.day}';

  bool _hasMessagesOn(DateTime date) => _messagesByDate.containsKey(_dateKey(date));

  void _changeMonth(int delta) {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + delta);
    });
  }

  List<_DayInfo> _buildMonthDays() {
    final firstDay = DateTime(_currentMonth.year, _currentMonth.month, 1);
    final daysInMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - 1; // Monday first
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final cells = <_DayInfo>[];
    for (var i = 0; i < leadingBlanks; i++) {
      cells.add(_DayInfo(date: firstDay.subtract(Duration(days: leadingBlanks - i)), inMonth: false, hasMessages: false, isToday: false, selected: false));
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(_currentMonth.year, _currentMonth.month, day);
      cells.add(_DayInfo(
        date: date,
        inMonth: true,
        hasMessages: _hasMessagesOn(date),
        isToday: _dateKey(date) == _dateKey(today),
        selected: _selectedDate != null && _dateKey(date) == _dateKey(_selectedDate!),
      ));
    }
    return cells;
  }

  @override
  Widget build(BuildContext context) {
    final messages = _selectedDate == null
        ? const <ChatMessage>[]
        : (_messagesByDate[_dateKey(_selectedDate!)] ?? const <ChatMessage>[]);
    final totalRecords = widget.messages.length;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0.5,
        title: const Text('按日期查找聊天记录'),
      ),
      body: Column(
        children: [
          // Month navigator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _changeMonth(-1)),
                Text('${_currentMonth.year}年${_currentMonth.month}月', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _changeMonth(1)),
              ],
            ),
          ),
          // Weekday header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: ['一', '二', '三', '四', '五', '六', '日'].map((w) {
                return Expanded(child: Center(child: Text(w, style: TextStyle(fontSize: 12, color: Colors.grey.shade500))));
              }).toList(),
            ),
          ),
          // Calendar grid
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.15,
              children: _buildMonthDays().map((day) => _buildDayCell(day)).toList(),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Text('共 $totalRecords 条记录', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                if (_selectedDate != null) ...[
                  const SizedBox(width: 8),
                  Text('· ${_selectedDate!.month}月${_selectedDate!.day}日', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                ],
              ],
            ),
          ),
          // Messages of the selected date
          Expanded(
            child: messages.isEmpty
                ? Center(
                    child: Text(
                      _selectedDate == null ? '选择有记录的日期查看' : '该日期暂无记录',
                      style: TextStyle(color: Colors.grey.shade500),
                    ),
                  )
                : ListView.separated(
                    itemCount: messages.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      return _MessageRow(message: message);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayCell(_DayInfo day) {
    final color = day.selected
        ? const Color(0xFF07C160)
        : (day.isToday ? const Color(0xFF07C160) : (day.hasMessages ? Colors.black87 : Colors.grey.shade400));
    return GestureDetector(
      onTap: () {
        if (!day.inMonth) {
          return;
        }
        setState(() {
          _selectedDate = day.date;
        });
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: day.selected ? const Color(0xFF07C160) : null,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${day.date.day}',
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: day.selected || day.isToday ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: day.hasMessages ? const Color(0xFF07C160) : Colors.transparent,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  final ChatMessage message;

  const _MessageRow({required this.message});

  @override
  Widget build(BuildContext context) {
    final date = DateTime.fromMillisecondsSinceEpoch(message.timestamp);
    final h = date.hour.toString().padLeft(2, '0');
    final m = date.minute.toString().padLeft(2, '0');
    final isSent = message.direction == ChatDirection.sent;

    String preview;
    switch (message.kind) {
      case ChatMessageKind.text:
        preview = message.text ?? '';
        break;
      case ChatMessageKind.image:
        preview = '[图片]';
        break;
      case ChatMessageKind.file:
        preview = '[文件] ${message.fileName ?? ''}';
        break;
    }

    return ListTile(
      dense: true,
      leading: Icon(
        isSent ? Icons.north_east : Icons.south_west,
        size: 18,
        color: isSent ? const Color(0xFF07C160) : Colors.orange,
      ),
      title: Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
      subtitle: Text(
        '${isSent ? '发出' : '接收'} · $h:$m',
        style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
      ),
    );
  }
}
