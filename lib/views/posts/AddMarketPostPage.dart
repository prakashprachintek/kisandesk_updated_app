import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import '../services/api_config.dart';
import '../../src/shared/presentation/widgets/app_message_dialog.dart';

class AddMarketPostPage extends StatefulWidget {
  @override
  _AddMarketPostPageState createState() => _AddMarketPostPageState();
}

class _AddMarketPostPageState extends State<AddMarketPostPage> {
  final _formKey = GlobalKey<FormState>();
  String _title = "";
  String _description = "";
  String _imageUrl = "";
  String _userId = "testUser";

  void _submitPost() async {
    if (_formKey.currentState!.validate()) {
      _formKey.currentState!.save();

      final url = Uri.parse("${KD.api}/admin/insert_market_post");

      Map<String, dynamic> postData = {
        "title": _title,
        "description": _description,
        "imageUrl": _imageUrl,
        "userId": _userId,
        "timestamp": DateTime.now().millisecondsSinceEpoch,
      };

      try {
        final response = await http.post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: json.encode(postData),
        );

        if (response.statusCode == 200) {
          await showAppMessageDialog(context,
              message: tr("Post_added_successfully"));
          if (mounted) Navigator.pop(context);
        } else {
          await showAppMessageDialog(context,
              message: "${tr('Error_adding_post')}: ${response.body}",
              isError: true);
        }
      } catch (error) {
        // Handle network or other errors
        await showAppMessageDialog(context,
            message: "${tr('Network_error')}: $error", isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Add_New_Market_Post").tr(),
      ),
      body: Padding(
        padding: EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                decoration: InputDecoration(labelText: "Title".tr()),
                validator: (value) => value == null || value.isEmpty
                    ? tr("Please_enter_a_title")
                    : null,
                onSaved: (value) => _title = value ?? "",
              ),
              TextFormField(
                decoration: InputDecoration(labelText: "Description".tr()),
                validator: (value) => value == null || value.isEmpty
                    ? tr("Please_enter_a_description")
                    : null,
                onSaved: (value) => _description = value ?? "",
                maxLines: 3,
              ),
              TextFormField(
                decoration: InputDecoration(labelText: "Image_URL".tr()),
                validator: (value) => value == null || value.isEmpty
                    ? tr("Please_enter_an_image_URL")
                    : null,
                onSaved: (value) => _imageUrl = value ?? "",
              ),
              SizedBox(height: 20),
              ElevatedButton(
                onPressed: _submitPost,
                child: Text("Submit").tr(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
