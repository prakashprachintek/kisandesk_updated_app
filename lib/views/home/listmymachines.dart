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

  @override
  void initState() {
    super.initState();
    fetchMachines();
    _fetchMachineryImages();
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
      print("Machinery Images Error: $e");
    }
  }

  Future<void> deleteMachine(String machineId) async {
    print("Deleting Machine ID: $machineId");

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/user/remove_my_machine"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "_id": machineId,
        }),
      );

      print("Delete Status Code: ${response.statusCode}");
      print("Delete Response: ${response.body}");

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
      print("Delete Error: $e");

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
    print("Full session data: ${UserSession.user}");
    print("Session _id: ${UserSession.userId}");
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

      print("MASTER DATA RESPONSE: $data");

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
      print("Master Data Error: $e");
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

      print("UPDATE RESPONSE: $data");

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
      print("Update Error: $e");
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
                    builder: (_) => const MachineOwnerDashboardPage()),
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
        body: isLoading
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
