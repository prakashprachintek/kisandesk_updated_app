import 'dart:async';
import 'dart:convert';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/user_session.dart';
import 'list_my_machinery_page.dart';
import '../services/api_config.dart';
import '../../src/shared/presentation/widgets/app_message_dialog.dart';
import '../../src/shared/presentation/widgets/smart_back_button.dart';
import '../machinery/machine_owner_dashboard_page.dart';
import '../machinery/machine_request_orders_page.dart';
import '../machinery/mytransactionspage.dart';

class ListMyMachinesPage extends StatefulWidget {
  const ListMyMachinesPage({Key? key}) : super(key: key);

  @override
  State<ListMyMachinesPage> createState() => _ListMyMachinesPageState();
}

class _ListMyMachinesPageState extends State<ListMyMachinesPage> {
  List machines = [];
  bool isLoading = true;
  Map<String, String> machineryImages = {};

  // ---------------------------------------------------------------------
  // External machine owners: machines come from
  // `machine_inventory/fetch_machine_inventory` (paged, searchable,
  // filterable by availability) instead of `user/get_my_machines`.
  // ---------------------------------------------------------------------
  bool get _isOwner => UserSession.isExternalMachineOwner;
  static const int _kPageSize = 10;
  int _currentPage = 1;
  int _total = 0;
  bool _isLoadingMore = false;
  String _search = '';
  String _availabilityFilter = ''; // '' = all
  Timer? _searchDebounce;
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    fetchMachines();
    _fetchMachineryImages();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_isOwner || _isLoadingMore || isLoading) return;
    if (machines.length >= _total) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _fetchInventory(reset: false);
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (value.trim() == _search) return;
      _search = value.trim();
      _fetchInventory(reset: true);
    });
  }

  Future<void> _fetchInventory({required bool reset}) async {
    final userId = UserSession.userId;
    if (userId == null) {
      setState(() => isLoading = false);
      return;
    }
    final page = reset ? 1 : _currentPage + 1;
    setState(() {
      if (reset) {
        isLoading = true;
      } else {
        _isLoadingMore = true;
      }
    });

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/machine_inventory/fetch_machine_inventory"),
        headers: KD.headers,
        body: jsonEncode({
          "userId": userId,
          "search": _search,
          "currentPage": page,
          "pageSize": _kPageSize,
          "availabilityStatus": _availabilityFilter,
        }),
      );
      final data = jsonDecode(response.body);
      if (!mounted) return;
      if (response.statusCode == 200 && data["status"] == "success") {
        final results = (data["results"] as List?) ?? [];
        setState(() {
          machines = reset ? results : [...machines, ...results];
          _total = (data["total"] as num?)?.toInt() ?? machines.length;
          _currentPage = page;
        });
      } else if (reset) {
        setState(() {
          machines = [];
          _total = 0;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (reset) {
        showAppMessageDialog(context,
            message: "Something_went_wrong._Please_try_again.".tr(),
            isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _fetchMachineryImages() async {
    try {
      final res = await http.post(
        Uri.parse("${KD.api}/app/get_master_data"),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({"type": "machine"}),
      );

      final data = jsonDecode(res.body);

      if (res.statusCode == 200 && data["status"] == "success") {
        final List machineryList = data["results"][0]["machinery_type"];
        final map = <String, String>{};
        for (final item in machineryList) {
          final name = item["name_in_english"]?.toString();
          final image = item["image"]?.toString();
          if (name != null && image != null && image.isNotEmpty) {
            map[name] = image;
          }
        }
        if (mounted) setState(() => machineryImages = map);
      }
    } catch (e) {
    }
  }

  Future<void> deleteMachine(String machineId) async {

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/user/remove_my_machine"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "_id": machineId,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data["status"] == "success") {
        setState(() {
          machines.removeWhere((m) => m["_id"] == machineId);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Machine_deleted_successfully").tr()),
        );
      } else {
        showAppMessageDialog(context,
            message: data['Message'] ?? "Failed_to_delete_machine".tr(),
            isError: true);
      }
    } catch (e) {

      showAppMessageDialog(context,
          message: "Something_went_wrong_while_deleting.".tr(), isError: true);
    }
  }

  void confirmDelete(String machineId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Delete_Machine".tr()),
        content: Text("Are_you_sure_you_want_to_delete_this_machine").tr(),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Cancel").tr(),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              deleteMachine(machineId);
            },
            child: const Text(
              "delete",
              style: TextStyle(color: Colors.red),
            ).tr(),
          ),
        ],
      ),
    );
  }

  Future<void> fetchMachines() async {
    if (_isOwner) return _fetchInventory(reset: true);
    final String? farmerId = UserSession.userId;

    if (farmerId == null) {
      setState(() => isLoading = false);

      showAppMessageDialog(context,
          message: tr("User_not_logged_in"), isError: true);
      return;
    }

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/user/get_my_machines"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"farmerId": farmerId}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data["status"] == "success") {
        setState(() {
          machines = data["results"] ?? [];
          isLoading = false;
        });
      } else {
        setState(() {
          machines = [];
          isLoading = false;
        });
      }
    } catch (e) {
      setState(() => isLoading = false);

      showAppMessageDialog(context,
          message: "Something_went_wrong._Please_try_again.".tr(),
          isError: true);
    }
  }

  Future<List<Map<String, dynamic>>> fetchWorkTypesForMachine(
      String machineName) async {
    try {
      final res = await http.post(
        Uri.parse("${KD.api}/app/get_master_data"),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({"type": "machine"}),
      );

      final data = jsonDecode(res.body);

      if (res.statusCode == 200 && data["status"] == "success") {
        // Get machinery list
        final List machineryList = data["results"][0]["machinery_type"];

        // Find correct machinery
        final machinery = machineryList.firstWhere(
          (item) => item["name_in_english"] == machineName,
          orElse: () => null,
        );

        if (machinery != null) {
          return List<Map<String, dynamic>>.from(machinery["work_types"]);
        }
      }
    } catch (e) {
    }

    return [];
  }

  Future<void> updateMachineWorkTypes(
      String machineId, List<String> workTypes) async {
    try {
      final response = await http.post(
        Uri.parse("${KD.api}/user/update_my_machine"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "_id": machineId,
          "workTypes": workTypes,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data["status"] == "success") {
        setState(() {
          final index = machines.indexWhere((m) => m["_id"] == machineId);
          if (index != -1) {
            machines[index]["work_types"] = workTypes;
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Machine_updated_successfully").tr(),
          ),
        );
      }
    } catch (e) {
    }
  }

  void showEditWorkTypesBottomSheet(Map machine) async {
    // Get selected work types
    List<String> selectedWorkTypes =
        List<String>.from(machine["work_types"] ?? []);

    // Get machine name (first machinery type)
    String machineName = (machine["machinery_type"] as List).first;

    // Fetch work types from master API
    List<Map<String, dynamic>> masterWorkTypes =
        await fetchWorkTypesForMachine(machineName);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateSheet) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 16,
                right: 16,
                top: 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "Edit_Work_Types",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ).tr(),
                  const SizedBox(height: 16),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: masterWorkTypes.length,
                      itemBuilder: (context, index) {
                        final item = masterWorkTypes[index];

                        final String name = item["type_in_english"];
                        final String image = item["image"] ?? "";

                        final bool isSelected =
                            selectedWorkTypes.contains(name);

                        return GestureDetector(
                          onTap: () {
                            setStateSheet(() {
                              if (isSelected) {
                                selectedWorkTypes.remove(name);
                              } else {
                                selectedWorkTypes.add(name);
                              }
                            });
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF2E7D65)
                                    : Colors.grey.shade300,
                                width: 2,
                              ),
                              color: isSelected
                                  ? Colors.green.shade50
                                  : Colors.white,
                            ),
                            child: Row(
                              children: [
                                // Image from API
                                if (image.isNotEmpty)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      image,
                                      width: 60,
                                      height: 60,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                else
                                  const Icon(Icons.image, size: 60),

                                const SizedBox(width: 12),

                                Expanded(
                                  child: Text(
                                    name,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),

                                Icon(
                                  isSelected
                                      ? Icons.check_circle
                                      : Icons.radio_button_unchecked,
                                  color: isSelected
                                      ? const Color(0xFF2E7D65)
                                      : Colors.grey,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2E7D65),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () async {
                        Navigator.pop(context);
                        await updateMachineWorkTypes(
                            machine["_id"], selectedWorkTypes);
                      },
                      child: const Text("Update").tr(),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget buildMachineCard(Map machine) {
    final List machineryTypes = machine["machinery_type"] ?? [];
    final List workTypes = machine["work_types"] ?? [];
    final String VehicleNumber = machine["vehicle_number"]?.toString() ?? "N/A";
    final String machineName =
        machineryTypes.isNotEmpty ? machineryTypes.first.toString() : "";
    final String? imageUrl = machineryImages[machineName];

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      elevation: 3,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            child: imageUrl == null || imageUrl.isEmpty
                ? Container(
                    height: 88,
                    width: double.infinity,
                    color: Colors.teal.shade50,
                    child: const Icon(Icons.agriculture,
                        size: 36, color: Colors.teal),
                  )
                : Image.network(
                    imageUrl,
                    height: 88,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      height: 88,
                      width: double.infinity,
                      color: Colors.teal.shade50,
                      child: const Icon(Icons.agriculture,
                          size: 36, color: Colors.teal),
                    ),
                  ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          machineName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.teal,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.more_vert, size: 18),
                        onSelected: (value) {
                          if (value == 'edit') {
                            showEditWorkTypesBottomSheet(machine);
                          } else if (value == 'delete') {
                            confirmDelete(machine["_id"]);
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                const Icon(Icons.edit,
                                    color: Colors.blue, size: 18),
                                const SizedBox(width: 8),
                                Text(tr('Edit_Work_Types')),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                const Icon(Icons.delete,
                                    color: Colors.red, size: 18),
                                const SizedBox(width: 8),
                                Text(tr('delete')),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Icon(Icons.directions_car,
                          size: 13, color: Colors.black54),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          VehicleNumber,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(
                      "${tr('Works')}: ${workTypes.join(', ')}",
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: Colors.grey[700]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Card for one `fetch_machine_inventory` item: machine, rate,
  /// availability, work types, pincodes and operator. No edit/delete menu:
  /// the old update/remove APIs only cover `get_my_machines` records.
  Widget buildInventoryCard(Map machine) {
    final String machineName = (machine["machine_name"] ?? "").toString();
    final List workTypes = machine["machine_type"] ?? [];
    final List pincodes = machine["pincodes"] ?? [];
    final String ownImage = (machine["image"] ?? "").toString();
    final String? imageUrl =
        ownImage.isNotEmpty ? ownImage : machineryImages[machineName];
    final rate = machine["rate_amount"];
    final String rateType = (machine["rate_type"] ?? "").toString();
    final String availability =
        (machine["availability_status"] ?? "").toString();
    final bool isAvailable = availability.toLowerCase() == 'available';
    final String operator = machine["is_self_operated"] == true
        ? tr('Myself')
        : (machine["operator_name"] ?? "").toString();
    const muted = TextStyle(fontSize: 11.5, color: Color(0xFF64748B));

    Widget placeholder() => Container(
          height: 88,
          width: double.infinity,
          color: Colors.teal.shade50,
          child: const Icon(Icons.agriculture, size: 36, color: Colors.teal),
        );

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              imageUrl == null || imageUrl.isEmpty
                  ? placeholder()
                  : Image.network(
                      imageUrl,
                      height: 88,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => placeholder(),
                    ),
              if (availability.isNotEmpty)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isAvailable
                          ? const Color(0xFF15803D)
                          : const Color(0xFF64748B),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isAvailable ? tr('MO_Available') : tr('MO_Unavailable'),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    machineName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.teal,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (rate != null)
                    Text(
                      rateType.isEmpty ? '₹$rate' : '₹$rate / $rateType',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  const SizedBox(height: 4),
                  if (workTypes.isNotEmpty)
                    Text(
                      "${tr('Works')}: ${workTypes.join(', ')}",
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  if (pincodes.isNotEmpty)
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 13, color: Color(0xFF64748B)),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(pincodes.join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: muted),
                        ),
                      ],
                    ),
                  const Spacer(),
                  if (operator.isNotEmpty)
                    Row(
                      children: [
                        const Icon(Icons.engineering_outlined,
                            size: 13, color: Color(0xFF64748B)),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(operator,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: muted),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Owner view: search + availability filter above a paged grid.
  Widget _buildOwnerBody() {
    const brand = Color(0xFF2E7D65);
    final filters = {
      '': tr('All'),
      'Available': tr('MO_Available'),
      'Unavailable': tr('MO_Unavailable'),
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: tr('MO_Search_machines'),
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: filters.entries
                .map((f) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f.value),
                        selected: _availabilityFilter == f.key,
                        selectedColor: brand.withOpacity(0.15),
                        onSelected: (_) {
                          if (_availabilityFilter == f.key) return;
                          setState(() => _availabilityFilter = f.key);
                          _fetchInventory(reset: true);
                        },
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: fetchMachines,
                  child: machines.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 80),
                            Icon(Icons.agriculture_outlined,
                                size: 64, color: Colors.grey.shade400),
                            const SizedBox(height: 16),
                            Text(
                              _search.isEmpty && _availabilityFilter.isEmpty
                                  ? "No_Machines_Added_Yet"
                                  : "No_machines_found",
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center,
                            ).tr(),
                          ],
                        )
                      : GridView.builder(
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          // Bottom space keeps the last row clear of the
                          // Add Machine button.
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 90),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            mainAxisExtent: 240,
                          ),
                          itemCount:
                              machines.length + (_isLoadingMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index >= machines.length) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            return buildInventoryCard(machines[index]);
                          },
                        ),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SmartPopScope(
      child: Scaffold(
        backgroundColor: Colors.grey.shade100,
        appBar: AppBar(
          leading: const SmartBackButton(),
          title: Text(
            "List_My_Machines",
            style: TextStyle(fontWeight: FontWeight.w600),
          ).tr(),
          backgroundColor: const Color(0xFF2E7D65),
          actions: [
            IconButton(
              icon: const Icon(Icons.list_alt_outlined),
              tooltip: tr('Request_List'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => _isOwner
                        ? const MachineRequestOrdersPage()
                        : const MachineOwnerDashboardPage()),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.receipt_long_outlined),
              tooltip: tr('Transactions'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MyTransactionsPage()),
              ),
            ),
          ],
        ),
        body: _isOwner
            ? _buildOwnerBody()
            : isLoading
            ? const Center(child: CircularProgressIndicator())
            : machines.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.agriculture_outlined,
                              size: 64, color: Colors.grey.shade400),
                          const SizedBox(height: 16),
                          Text(
                            "No_Machines_Added_Yet",
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold),
                            textAlign: TextAlign.center,
                          ).tr(),
                          const SizedBox(height: 8),
                          Text(
                            "Tap_Add_Machine_Below_To_Get_Started",
                            style: TextStyle(
                                fontSize: 14, color: Colors.grey.shade600),
                            textAlign: TextAlign.center,
                          ).tr(),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: fetchMachines,
                    child: GridView.builder(
                      padding: const EdgeInsets.all(10),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        mainAxisExtent: 230,
                      ),
                      itemCount: machines.length,
                      itemBuilder: (context, index) {
                        return buildMachineCard(machines[index]);
                      },
                    ),
                  ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: const Color(0xFF2E7D65),
          icon: const Icon(Icons.add),
          label: const Text("Add_Machine").tr(),
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const ListMyMachineryPage(),
              ),
            );

            fetchMachines(); // Refresh after returning
          },
        ),
      ),
    );
  }
}
