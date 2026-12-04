import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'auth/jwt_service.dart';
import 'repositories/music_repository.dart';
import 'routes/api_router.dart';

/// Creates the Shelf HTTP pipeline with CORS, JSON error recovery, and API routes.
Handler createDreamServerHandler({
  required MusicRepository repository,
  required JwtService jwtService,
}) {
  final apiRouter = ApiRouter(repository: repository, jwtService: jwtService);

  final errorMiddleware = createMiddleware(
    errorHandler: (Object error, StackTrace stackTrace) {
      return Response.internalServerError(
        body: jsonEncode({
          'success': false,
          'data': null,
          'error': {'code': 'INTERNAL_ERROR', 'message': error.toString()},
        }),
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    },
  );

  return const Pipeline()
      .addMiddleware(corsHeaders())
      .addMiddleware(errorMiddleware)
      .addHandler(apiRouter.router.call);
}
