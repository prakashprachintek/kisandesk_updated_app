import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'dart:convert';
import 'package:intl/intl.dart';

class PostDetailsPage extends StatelessWidget {
  final Map<String, dynamic> post;

  const PostDetailsPage({Key? key, required this.post}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Parse timestamp if available
    DateTime? postTime;
    try {
      if (post["timestamp"] != null && post["timestamp"].toString().isNotEmpty) {
        postTime = DateTime.parse(post["timestamp"]);
      }
    } catch (e) {
      // Ignore parsing errors
      postTime = null;
    }
    String formattedTime = postTime != null
        ? DateFormat('yyyy-MM-dd – kk:mm').format(postTime)
        : "N/A";

    return Scaffold(
      appBar: AppBar(
        title: Text(post["cropName"] ?? tr("Post_Details")),
        backgroundColor: Color(0xFF00AD83),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Display image from Base64 data
            post["base64Image"] != null && post["base64Image"].toString().isNotEmpty
                ? Image.memory(
              base64Decode(post["base64Image"]),
              fit: BoxFit.cover,
              height: 250,
            )
                : Container(
              height: 250,
              color: Colors.grey,
              child: Center(child: Text("No_Image").tr()),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post["cropName"] ?? tr("No_Crop_Name"),
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "${tr('Price')}: ₹${post["price"]?.toString() ?? "0"}",
                    style: TextStyle(fontSize: 20, color: Colors.green),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "${tr('Quantity')}: ${post["quantity"]?.toString() ?? "0"}",
                    style: TextStyle(fontSize: 16),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "${tr('Category')}: ${post["category"] ?? tr('N/A')}",
                    style: TextStyle(fontSize: 16),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "${tr('Description')}:",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    post["description"] ?? tr("No_description_available"),
                    style: TextStyle(fontSize: 16),
                  ),
                  Divider(height: 24, thickness: 1),
                  Text(
                    "${tr('Location_Details')}:",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "${tr('District')}: ${post["district"] ?? tr('N/A')}",
                    style: TextStyle(fontSize: 16),
                  ),
                  Text(
                    "${tr('Taluka')}: ${post["taluka"] ?? tr('N/A')}",
                    style: TextStyle(fontSize: 16),
                  ),
                  Text(
                    "${tr('Village')}: ${post["village"] ?? tr('N/A')}",
                    style: TextStyle(fontSize: 16),
                  ),
                  Text(
                    "${tr('State')}: ${post["state"] ?? tr('N/A')}",
                    style: TextStyle(fontSize: 16),
                  ),
                  Text(
                    "${tr('Pincode')}: ${post["pincode"] ?? tr('N/A')}",
                    style: TextStyle(fontSize: 16),
                  ),
                  Divider(height: 24, thickness: 1),
                  Text(
                    "${tr('Contact_Information')}:",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "${tr('Phone')}: ${post["phoneNumber"] ?? tr('N/A')}",
                    style: TextStyle(fontSize: 16),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "${tr('Posted_on')}: $formattedTime",
                    style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                  ),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}
