import 'package:flutter/material.dart';
import "package:cached_network_image/cached_network_image.dart";

class CachedImageWidget extends StatelessWidget {
  final String imageUrl;
  final double width;
  final double height;
  final BoxFit fit;
  final int? memCacheWidth;
  final int? memCacheHeight;

  const CachedImageWidget({
    super.key,
    required this.imageUrl,
    this.width = 100,
    this.height = 120,
    this.fit = BoxFit.fill,
    this.memCacheWidth,
    this.memCacheHeight,
  });

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: width,
      height: height,
      fit: fit,
      // Decode network images at their display resolution instead of full
      // size, so list/grid thumbnails don't pay for a full-resolution decode.
      memCacheWidth: memCacheWidth,
      memCacheHeight: memCacheHeight,

      placeholder: (context, url) => Container(
        width: width,
        height: height,
        color: Colors.grey[300], // Background color while loading
        child: const Center(
          //child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),

      // 2. Error Widget if the image fails to load
      errorWidget: (context, url, error) => Image.asset(
        'assets/land1.jpg',
        width: width,
        height: height,
        fit: BoxFit.cover,
        ),
    );
  }
}